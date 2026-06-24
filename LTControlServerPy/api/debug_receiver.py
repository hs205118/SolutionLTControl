"""
程序调试 — 接收调试 API
支持 HTTP/TCP 接收硬件或模拟器发送的原始数据，并通过 SSE 实时推送到管理后台页面。
该调试接口不校验、不解析、不入库，只用于判断服务器是否收到数据以及收到的原始内容。

修改时间：2026-06-16
修改原因：新增程序调试→接收调试功能，支持硬件设备数据实时接收与展示
"""
from __future__ import annotations

import os
import queue
import socket
import threading
import json
import time
from datetime import datetime, timezone

from flask import Blueprint, request, jsonify, Response, current_app

debug_receiver_bp = Blueprint('debug_receiver', __name__)

# ── 线程安全的消息存储与 SSE 广播 ──────────────────────────────────────────
_debug_max_messages = 500
_debug_messages: list[dict] = []
_debug_messages_lock = threading.Lock()
_debug_store_lock = threading.Lock()

# SSE 客户端队列注册表
_debug_clients: list[queue.Queue] = []
_debug_clients_lock = threading.Lock()

_debug_tcp_state: dict = {
    'running': False,
    'server_socket': None,
    'server_thread': None,
    'active_connections': 0,
    'host': None,
    'port': None,
    'start_time': None,
}


def _get_app_config(app=None) -> dict:
    if app is not None:
        return app.config
    try:
        return current_app.config
    except RuntimeError:
        return {}


def _debug_receiver_enabled(app=None) -> bool:
    """统一判断调试接收接口是否允许对外提供。

    这个开关默认关闭，避免生产环境长期暴露一个“能收原始报文、能查历史、能清空历史”的无认证入口。
    测试环境或本地联调时，只要显式把 `DEBUG_RECEIVER_ENABLED` 设为 `true` 即可启用。
    """
    return bool(_get_app_config(app).get('DEBUG_RECEIVER_ENABLED'))


def _debug_receiver_disabled_response():
    """返回统一的禁用响应，便于前端和测试断言。"""
    return jsonify(Success=False, Message='Debug receiver is disabled by configuration'), 410


def _resolve_debug_receiver_origin(app=None) -> str:
    """为 SSE 响应挑选允许的 Origin。

    当配置里没有白名单时，不返回 `*`，而是返回 `null`，这样浏览器不会把该 SSE 端点当成公开跨站资源。
    当白名单存在时，只在请求 Origin 命中白名单时回写该 Origin。
    """
    config = _get_app_config(app)
    allowed = config.get('DEBUG_RECEIVER_ALLOWED_ORIGINS') or []
    request_origin = request.headers.get('Origin', '').strip()
    if request_origin and request_origin in allowed:
        return request_origin
    return 'null'


def _message_store_path(app=None) -> str:
    config = _get_app_config(app)
    base_dir = config.get('BASE_DIR') or os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
    log_dir = os.path.join(base_dir, 'logs')
    os.makedirs(log_dir, exist_ok=True)
    return os.path.join(log_dir, 'debug_receiver_messages.jsonl')


def _read_stored_messages(after_id: int = 0, limit: int = 200, app=None) -> list[dict]:
    path = _message_store_path(app)
    if not os.path.exists(path):
        return []
    rows: list[dict] = []
    with _debug_store_lock:
        with open(path, 'r', encoding='utf-8') as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    msg = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if int(msg.get('id') or 0) > after_id:
                    rows.append(msg)
    return rows[-limit:]


def _append_stored_message(message: dict, app=None) -> None:
    path = _message_store_path(app)
    with _debug_store_lock:
        with open(path, 'a', encoding='utf-8') as f:
            f.write(json.dumps(message, ensure_ascii=False) + '\n')


def _clear_stored_messages(app=None) -> None:
    path = _message_store_path(app)
    with _debug_store_lock:
        with open(path, 'w', encoding='utf-8'):
            pass


def _safe_text(raw: bytes) -> str:
    if not raw:
        return ''
    return raw.decode('utf-8', errors='replace')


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


def _remember_and_broadcast(message: dict, app=None) -> None:
    """保存接收记录并推送到页面。"""
    with _debug_messages_lock:
        _debug_messages.append(message)
        if len(_debug_messages) > _debug_max_messages:
            del _debug_messages[:-_debug_max_messages]
    _append_stored_message(message, app)
    _broadcast_to_sse_clients(message)


def _make_debug_message(
    *,
    raw_bytes: bytes,
    client_ip: str,
    content_type: str,
    user_agent: str,
    source: str,
    hardware_id: str = '',
) -> dict:
    received_at = datetime.now(timezone.utc).isoformat()
    raw_hex = raw_bytes.hex()
    raw_text = _safe_text(raw_bytes)
    return {
        'id': int(time.time() * 1000000),
        'receivedAt': received_at,
        'hardwareId': hardware_id,
        'payloadHex': raw_hex,
        'rawHex': raw_hex,
        'rawText': raw_text,
        'rawLength': len(raw_bytes),
        'clientIp': client_ip,
        'contentType': content_type,
        'userAgent': user_agent,
        'source': source,
        'parsed': None,
    }


# ── API 路由 ────────────────────────────────────────────────────────────────

@debug_receiver_bp.route('/upload', methods=['POST'])
def upload():
    """
    接收硬件设备上传的原始 HTTP 数据。
    调试接口不校验、不解析、不入库，只记录请求 body 的原始内容。
    """
    if not _debug_receiver_enabled():
        return _debug_receiver_disabled_response()

    raw_body = request.get_data(cache=True) or b''
    data = request.get_json(silent=True) or {}
    hardware_id = ''
    if isinstance(data, dict):
        hardware_id = str(data.get('HardwareId') or data.get('hardwareId') or '').strip()
    client_ip = request.headers.get('X-Forwarded-For', request.remote_addr) or 'unknown'
    content_type = request.headers.get('Content-Type', 'unknown')
    user_agent = request.headers.get('User-Agent', 'unknown')

    message = _make_debug_message(
        raw_bytes=raw_body,
        client_ip=client_ip,
        content_type=content_type,
        user_agent=user_agent,
        source='HTTP',
        hardware_id=hardware_id,
    )
    _remember_and_broadcast(message)

    current_app.logger.info(
        'debug_receiver: source=HTTP bytes=%s hex=%s client_ip=%s',
        message['rawLength'],
        message['rawHex'],
        client_ip,
    )

    return jsonify(Success=True, Message='Received',
                   Data={'receivedAt': message['receivedAt'], 'rawLength': message['rawLength']})


@debug_receiver_bp.route('/messages', methods=['GET'])
def messages():
    """
    轮询方式获取最近收到的消息（用于页面初始化或轮询刷新）。
    参数：
        afterId  - 只返回该 ID 之后的消息
        limit    - 最多返回条数，默认 200
    """
    if not _debug_receiver_enabled():
        return _debug_receiver_disabled_response()

    after_id = request.args.get('afterId', type=int, default=0)
    limit = request.args.get('limit', type=int, default=200)

    result = _read_stored_messages(after_id=after_id, limit=limit)
    return jsonify(Success=True, Data=result, Count=len(result))


@debug_receiver_bp.route('/messages', methods=['DELETE'])
def clear_messages():
    """清空所有已接收的消息"""
    if not _debug_receiver_enabled():
        return _debug_receiver_disabled_response()

    with _debug_messages_lock:
        count = len(_debug_messages)
        _debug_messages.clear()
    stored_count = len(_read_stored_messages(limit=_debug_max_messages))
    _clear_stored_messages()
    current_app.logger.info('debug_receiver: cleared %d messages', count)
    return jsonify(Success=True, Message=f'Cleared {max(count, stored_count)} messages')


@debug_receiver_bp.route('/tcpStatus', methods=['GET'])
def tcp_status():
    """返回接收调试 TCP 监听状态。"""
    if not _debug_receiver_enabled():
        return _debug_receiver_disabled_response()

    return jsonify(Success=True, Data={
        'running': _debug_tcp_state['running'],
        'host': _debug_tcp_state['host'],
        'port': _debug_tcp_state['port'],
        'activeConnections': _debug_tcp_state['active_connections'],
        'startTime': _debug_tcp_state['start_time'],
    })


@debug_receiver_bp.route('/stream')
def stream():
    """
    SSE (Server-Sent Events) 端点 — 实时推送收到的数据。
    前端通过 EventSource 连接此端点即可收到实时消息。
    """

    if not _debug_receiver_enabled():
        return _debug_receiver_disabled_response()

    def event_stream():
        client_queue: queue.Queue = queue.Queue(maxsize=256)
        with _debug_clients_lock:
            _debug_clients.append(client_queue)

        try:
            # 首先发送已有的最近消息
            recent = _read_stored_messages(limit=50)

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
            'Access-Control-Allow-Origin': _resolve_debug_receiver_origin(),
        },
    )


def _handle_debug_tcp_client(conn: socket.socket, addr: tuple, app) -> None:
    log = app.logger
    conn.settimeout(30.0)
    log.info('debug_receiver_tcp: connection established addr=%s', addr)

    def _record_chunk(chunk: bytes) -> None:
        message = _make_debug_message(
            raw_bytes=chunk,
            client_ip=addr[0],
            content_type='tcp/raw',
            user_agent=f'tcp:{addr[0]}:{addr[1]}',
            source='TCP',
        )
        _remember_and_broadcast(message, app)
        log.info(
            'debug_receiver_tcp: bytes=%s hex=%s addr=%s',
            message['rawLength'],
            message['rawHex'],
            addr,
        )

    try:
        while True:
            try:
                chunk = conn.recv(4096)
            except socket.timeout:
                log.info('debug_receiver_tcp: connection timeout addr=%s', addr)
                break
            except ConnectionResetError:
                log.info('debug_receiver_tcp: connection reset addr=%s', addr)
                break

            if not chunk:
                break

            _record_chunk(chunk)
    except Exception as e:
        log.exception('debug_receiver_tcp: connection error addr=%s error=%s', addr, e)
    finally:
        try:
            conn.close()
        except Exception:
            pass
        _debug_tcp_state['active_connections'] = max(0, _debug_tcp_state['active_connections'] - 1)
        log.info(
            'debug_receiver_tcp: connection closed addr=%s active=%s',
            addr,
            _debug_tcp_state['active_connections'],
        )


def start_debug_tcp_receiver_server(app, host: str = '0.0.0.0', port: int = 5002) -> None:
    """启动程序调试→接收调试 TCP 监听服务。"""
    if _debug_tcp_state['running']:
        app.logger.warning('debug_receiver_tcp: server is already running')
        return

    try:
        server_socket = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        server_socket.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        server_socket.bind((host, port))
        server_socket.listen(64)
        server_socket.settimeout(1.0)
    except OSError as e:
        app.logger.error('debug_receiver_tcp: failed to bind %s:%s: %s', host, port, e)
        return

    _debug_tcp_state.update({
        'running': True,
        'server_socket': server_socket,
        'host': host,
        'port': port,
        'start_time': datetime.now(timezone.utc).isoformat(),
    })

    def _accept_loop() -> None:
        app.logger.info('debug_receiver_tcp: server started on %s:%s', host, port)
        while _debug_tcp_state['running']:
            try:
                conn, addr = server_socket.accept()
            except socket.timeout:
                continue
            except OSError:
                if _debug_tcp_state['running']:
                    app.logger.exception('debug_receiver_tcp: accept error')
                break

            _debug_tcp_state['active_connections'] += 1
            threading.Thread(
                target=_handle_debug_tcp_client,
                args=(conn, addr, app),
                daemon=True,
                name=f'debug-tcp-{addr}',
            ).start()

        try:
            server_socket.close()
        except Exception:
            pass
        app.logger.info('debug_receiver_tcp: server stopped')

    server_thread = threading.Thread(
        target=_accept_loop,
        daemon=True,
        name='debug-tcp-accept',
    )
    server_thread.start()
    _debug_tcp_state['server_thread'] = server_thread
