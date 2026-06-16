"""
程序调试 — 接收调试 API
支持 HTTP POST 接收硬件 DTU (银尔达) 发送的 LT 协议帧数据，
并通过 SSE 实时推送到管理后台页面。
接口格式兼容 relay_ingest，硬件只需将 URL 改为 /api/debugReceiver/upload 即可。

修改时间：2026-06-16
修改原因：新增程序调试→接收调试功能，支持硬件设备数据实时接收与展示
"""
import queue
import threading
import json
import time
import hashlib
import hmac
from datetime import datetime, timezone

from flask import Blueprint, request, jsonify, Response, current_app

debug_receiver_bp = Blueprint('debug_receiver', __name__)

# ── 线程安全的消息存储与 SSE 广播 ──────────────────────────────────────────
_debug_max_messages = 500
_debug_messages: list[dict] = []
_debug_messages_lock = threading.Lock()

# SSE 客户端队列注册表
_debug_clients: list[queue.Queue] = []
_debug_clients_lock = threading.Lock()


def _parse_lt_frame(payload_hex: str) -> dict | None:
    """解析 11 字节 LT 协议帧，返回可读字段；解析失败返回 None"""
    try:
        raw = bytes.fromhex(payload_hex)
    except (ValueError, TypeError):
        return None
    if len(raw) < 11 or raw[0] != 0x10 or raw[1] != 0x08:
        return None
    device_code = raw[2]
    unit_code = raw[3]
    digits = [raw[4], raw[5], raw[6], raw[7], raw[8]]
    value = digits[0] * 10000 + digits[1] * 1000 + digits[2] * 100 + digits[3] * 10 + digits[4]
    flag = raw[9]
    decimal_places = flag % 5
    negative = flag >= 5
    sign = '-' if negative else ''
    divisor = 10 ** decimal_places
    display_value = f'{sign}{value / divisor:.{decimal_places}f}'

    # Verify checksum
    checksum_calc = sum(raw[1:10]) & 0xff
    checksum_ok = raw[10] == checksum_calc

    return {
        'deviceCode': device_code,
        'unitCode': unit_code,
        'integerValue': value,
        'decimalPlaces': decimal_places,
        'negative': negative,
        'displayValue': display_value,
        'checksumValid': checksum_ok,
    }


def _broadcast_to_sse_clients(message: dict) -> None:
    """将消息推送到所有已连接的 SSE 客户端"""
    dead: list[queue.Queue] = []
    with _debug_clients_lock:
        for q in _debug_clients:
            try:
                q.put_nowait(message)
            except queue.Full:
                dead.append(q)
        for q in dead:
            try:
                _debug_clients.remove(q)
            except ValueError:
                pass


# ── API 路由 ────────────────────────────────────────────────────────────────

@debug_receiver_bp.route('/upload', methods=['POST'])
def upload():
    """
    接收硬件设备上传的 LT 协议帧数据。
    请求格式（JSON）：
        HardwareId   - 硬件标识
        PayloadHex   - 11 字节 LT 帧的十六进制字符串
        Timestamp    - ISO 8601 UTC 时间戳 (可选签名校验)
        Signature    - HMAC-SHA256(timestamp.payload, shared_secret) (可选)
    """
    data = request.get_json(silent=True) or {}
    hardware_id = (data.get('HardwareId') or '').strip()
    payload_hex = (data.get('PayloadHex') or '').strip()

    if not hardware_id or not payload_hex:
        return jsonify(Success=False, Message='HardwareId and PayloadHex are required'), 400

    # 记录接收时间
    received_at = datetime.now(timezone.utc).isoformat()

    # 获取客户端 IP 和来源信息
    client_ip = request.headers.get('X-Forwarded-For', request.remote_addr) or 'unknown'
    content_type = request.headers.get('Content-Type', 'unknown')
    user_agent = request.headers.get('User-Agent', 'unknown')

    # 解析帧
    parsed = _parse_lt_frame(payload_hex)

    message = {
        'id': int(time.time() * 1000000),  # 微秒级 ID
        'receivedAt': received_at,
        'hardwareId': hardware_id,
        'payloadHex': payload_hex,
        'clientIp': client_ip,
        'contentType': content_type,
        'userAgent': user_agent,
        'parsed': parsed,
    }

    # 存入消息列表
    with _debug_messages_lock:
        _debug_messages.append(message)
        if len(_debug_messages) > _debug_max_messages:
            _debug_messages = _debug_messages[-_debug_max_messages:]

    # 广播到 SSE 客户端
    _broadcast_to_sse_clients(message)

    current_app.logger.info(
        'debug_receiver: hardware_id=%s payload=%s parsed=%s client_ip=%s',
        hardware_id, payload_hex,
        json.dumps(parsed, ensure_ascii=False) if parsed else 'parse_failed',
        client_ip,
    )

    return jsonify(Success=True, Message='Received',
                   Data={'parsed': parsed, 'receivedAt': received_at})


@debug_receiver_bp.route('/messages', methods=['GET'])
def messages():
    """
    轮询方式获取最近收到的消息（用于页面初始化或轮询刷新）。
    参数：
        afterId  - 只返回该 ID 之后的消息
        limit    - 最多返回条数，默认 200
    """
    after_id = request.args.get('afterId', type=int, default=0)
    limit = request.args.get('limit', type=int, default=200)

    with _debug_messages_lock:
        result = [m for m in _debug_messages if m['id'] > after_id]
        result = result[-limit:]

    return jsonify(Success=True, Data=result, Count=len(result))


@debug_receiver_bp.route('/messages', methods=['DELETE'])
def clear_messages():
    """清空所有已接收的消息"""
    with _debug_messages_lock:
        count = len(_debug_messages)
        _debug_messages.clear()
    current_app.logger.info('debug_receiver: cleared %d messages', count)
    return jsonify(Success=True, Message=f'Cleared {count} messages')


@debug_receiver_bp.route('/stream')
def stream():
    """
    SSE (Server-Sent Events) 端点 — 实时推送收到的数据。
    前端通过 EventSource 连接此端点即可收到实时消息。
    """

    def event_stream():
        client_queue: queue.Queue = queue.Queue(maxsize=256)
        with _debug_clients_lock:
            _debug_clients.append(client_queue)

        try:
            # 首先发送已有的最近消息
            with _debug_messages_lock:
                recent = list(_debug_messages[-50:])  # 最近 50 条

            for msg in recent:
                yield f'data: {json.dumps(msg, ensure_ascii=False)}\n\n'

            yield 'event: connected\ndata: {"status":"ok"}\n\n'

            # 持续监听新消息
            heartbeat_interval = 15  # 15 秒心跳
            last_heartbeat = time.time()

            while True:
                try:
                    msg = client_queue.get(timeout=1.0)
                    yield f'data: {json.dumps(msg, ensure_ascii=False)}\n\n'
                except queue.Empty:
                    # 发送心跳保持连接
                    now = time.time()
                    if now - last_heartbeat >= heartbeat_interval:
                        yield ': heartbeat\n\n'
                        last_heartbeat = now

        except GeneratorExit:
            pass
        finally:
            with _debug_clients_lock:
                try:
                    _debug_clients.remove(client_queue)
                except ValueError:
                    pass

    return Response(
        event_stream(),
        mimetype='text/event-stream',
        headers={
            'Cache-Control': 'no-cache',
            'X-Accel-Buffering': 'no',
            'Access-Control-Allow-Origin': '*',
        },
    )
