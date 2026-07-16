# 修改时间：2026-06-16  修改原因：新增 TCP 中转设备接入服务，支持基于 IMEI 的原始 TCP 数据接收
"""
TCP 中转设备接入服务（TCP Relay Ingest Server）

协议格式（原始字节流）：
  帧头：0x10 0x08
  数据：8 字节 LT 测量数据
  校验：1 字节累加和（从 0x08 开始累加，不含 0x10 和自身）
  IMEI：15 位 ASCII 数字

数据流示例（共 26 字节）：
  [0x10, 0x08, prod_code, func_code, d1, d2, d3, d4, d5, decimal_flag, checksum,
   '8', '6', 'X', 'X', 'X', 'X', 'X', 'X', 'X', 'X', 'X', 'X', 'X', 'X', 'X']

错误响应（成功时不返回）：
  0xAA 0x01 — IMEI 未注册
  0xAA 0x02 — IMEI 已注册但未激活
  0xAA 0x03 — 设备尚未开始远程采集
  0xAA 0xFF — 其他未定义错误（如数据库写入失败）
"""
from __future__ import annotations

import logging
import random
import select
import socket
import struct
import threading
import time
import uuid
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Optional

from extensions import db
from models.device import Device, DeviceBinding
from models.user import User
from dashboard.live_cache import upsert_live_session
from dashboard.realtime import notify_dashboard_users
from dashboard.measurement_session import get_running_session
from device_binding_cache import get_device_binding_user_ids
from gateway_ingest.parser import parse_measurement
from membership.service import get_device_membership
from storage.measurement_records import append_measurement_packets
from storage.session_management_cache import session_management_cache

# ─── 日志 ──────────────────────────────────────────────────────────────────────
_imei_warn_logger = logging.getLogger('imei_warning')

_FRAME_HEADER = bytes([0x10, 0x08])
_FRAME_LENGTH = 11       # 2 头 + 8 数据 + 1 校验
_IMEI_LENGTH = 15        # 标准 IMEI 为 15 位 ASCII 数字
_PACKET_LENGTH = _FRAME_LENGTH + _IMEI_LENGTH  # 完整包：26 字节

# 错误响应码
_ERR_NOT_REGISTERED = bytes([0xAA, 0x01])
_ERR_NOT_ACTIVATED = bytes([0xAA, 0x02])
_ERR_NOT_MEASURING = bytes([0xAA, 0x03])
_ERR_DB_FAILURE = bytes([0xAA, 0xFF])


@dataclass
class TcpConnState:
    """单个 TCP 连接的状态追踪"""
    addr: tuple
    buffer: bytearray
    first_imei: Optional[str] = None    # 该连接首次校验成功的 IMEI
    device_id_cache: Optional[int] = None  # 缓存已查询到的 device_id
    activation_cached: Optional[bool] = None  # 缓存激活状态（True=已激活）
    activation_checked_at: float = 0.0
    activation_cache_ttl: float = 0.0
    created_at: float = 0.0

    def __post_init__(self):
        self.created_at = time.time()


@dataclass
class ParsedTcpPacket:
    """TCP 数据包解析结果"""
    measurement_bytes: bytes        # 11 字节原始测量帧
    measurement_hex: str            # 22 字符 hex
    imei: str                       # 15 位 IMEI
    parse_ok: bool
    message: str


# ─── 协议解析 ──────────────────────────────────────────────────────────────────

def try_parse_tcp_packet(data: bytes | bytearray) -> tuple[Optional[ParsedTcpPacket], int, str]:
    """尝试从字节缓冲区解析一个完整 TCP 数据包。

    修改时间：2026-07-14  修改原因：补充中转设备 TCP 拆包/粘包流程说明。
    socket.recv 返回的是任意长度字节块，不保证一次正好收到 26 字节。本函数从连接专属
    buffer 中扫描 0x10 0x08，等待完整的“11 字节测量帧 + 15 字节 IMEI”，一次只消费
    一个完整包；剩余字节继续循环解析，从而同时支持半包、粘包和前导噪声。

    Args:
        data: 待解析的字节缓冲区（bytearray 或 bytes）

    Returns:
        (packet, consumed_bytes, error_message)
        - packet: 成功时为 ParsedTcpPacket，失败为 None
        - consumed_bytes: 成功时消耗的字节数；失败时建议跳过的字节数（找下一个 0x10）
        - error_message: 失败原因
    """
    buf = data if isinstance(data, bytearray) else bytearray(data)
    buf_len = len(buf)

    # 1. 查找帧头 0x10 0x08
    header_pos = -1
    for i in range(buf_len - 1):
        if buf[i] == 0x10 and buf[i + 1] == 0x08:
            header_pos = i
            break

    if header_pos < 0:
        # 没有找到帧头：最多保留最后 1 个字节（可能是 0x10），跳过其余
        skip = max(0, buf_len - 1)
        return None, skip, 'no header found'

    # 如果有前导无效字节
    if header_pos > 0:
        skip = header_pos
        return None, skip, f'skipped {header_pos} leading bytes'

    # 帧头在位置 0

    # 2. 检查是否有足够数据构成完整帧（11 字节）
    if buf_len < _FRAME_LENGTH:
        return None, 0, f'need {_FRAME_LENGTH} bytes for frame, got {buf_len}'

    # 3. 校验累加和
    calc_checksum = sum(buf[1:10]) & 0xFF
    actual_checksum = buf[10]
    if calc_checksum != actual_checksum:
        # 校验失败：丢弃第一个字节，重新扫描
        return None, 1, f'checksum mismatch: calc=0x{calc_checksum:02x} got=0x{actual_checksum:02x}'

    # 4. 帧校验通过，提取 IMEI
    if buf_len < _PACKET_LENGTH:
        return None, 0, f'need {_PACKET_LENGTH} bytes total, got {buf_len}'

    # 5. 提取并验证 IMEI（15 位 ASCII 数字）
    imei_bytes = buf[_FRAME_LENGTH:_PACKET_LENGTH]
    try:
        imei = imei_bytes.decode('ascii')
    except UnicodeDecodeError:
        # IMEI 解码失败：跳过整个帧，重新扫描
        return None, _FRAME_LENGTH, 'IMEI contains non-ASCII bytes'

    if len(imei) != _IMEI_LENGTH or not imei.isdigit():
        # IMEI 格式不正确（长度不够或非纯数字）：跳过帧，重新扫描
        return None, _FRAME_LENGTH, f'invalid IMEI format: {imei}'

    # 6. 构造解析结果
    frame_bytes = bytes(buf[0:_FRAME_LENGTH])
    measurement_hex = frame_bytes.hex()

    packet = ParsedTcpPacket(
        measurement_bytes=frame_bytes,
        measurement_hex=measurement_hex,
        imei=imei,
        parse_ok=True,
        message='ok',
    )
    return packet, _PACKET_LENGTH, ''


# ─── 业务处理 ──────────────────────────────────────────────────────────────────

def _process_valid_packet(packet: ParsedTcpPacket, state: TcpConnState) -> tuple[Optional[bytes], str]:
    """处理一个校验通过的 TCP 数据包，执行 IMEI 注册校验、激活检查、数据入库。

    Returns:
        (response_bytes_or_None, log_message)
    """
    imei = packet.imei

    # IMEI 一致性检查（同一连接首次校验成功后记录 IMEI，后续必须一致）
    if state.first_imei is None:
        state.first_imei = imei
    elif state.first_imei != imei:
        _imei_warn_logger.warning(
            f'TCP 连接 {state.addr} IMEI 不一致：期望={state.first_imei}，实际={imei}，'
            f'数据 hex={packet.measurement_hex}'
        )
        # IMEI 不一致时仍然使用当前 IMEI 继续处理，但发出警告
        state.first_imei = imei
        # 清除缓存以便重新查询
        state.device_id_cache = None
        state.activation_cached = None
        state.activation_checked_at = 0.0

    # ── 如果已缓存设备信息，跳过数据库查询 ──
    from flask import current_app
    cache_ttl = max(0, int(current_app.config.get('RELAY_ACTIVATION_CACHE_TTL_SECONDS', 60)))
    if (
        state.device_id_cache is not None
        and state.activation_cached
        and time.monotonic() - state.activation_checked_at < state.activation_cache_ttl
    ):
        # 已缓存成功，直接使用
        device_id = state.device_id_cache
        response = _write_measurement(device_id, imei, packet)
        action = 'cached_device_written' if response is None else f'cached_device_rejected_{response.hex()}'
        return response, action

    # ── IMEI 设备查询 ──
    device = Device.query.filter_by(hardware_id=imei, is_deleted=False).first()
    if not device:
        return _ERR_NOT_REGISTERED, f'IMEI={imei} not registered'
    state.device_id_cache = device.id
    device_id = device.id

    # ── 绑定检查 ──
    binding_exists = DeviceBinding.query.filter_by(device_id=device_id, is_deleted=False).first()
    if not binding_exists:
        state.activation_cached = False
        return _ERR_NOT_ACTIVATED, f'IMEI={imei} device not bound to any user'

    # ── 激活状态检查 ──
    owner_binding = DeviceBinding.query.filter_by(
        device_id=device_id, is_owner=True, is_deleted=False
    ).first()
    is_activated = False
    if owner_binding:
        owner_user = User.query.filter_by(id=owner_binding.user_id, is_deleted=False).first()
        if not (owner_user and owner_user.is_admin):
            membership = get_device_membership(device_id)
            if not membership or not membership.is_active:
                state.activation_cached = False
                return _ERR_NOT_ACTIVATED, (
                    f'IMEI={imei} not activated (expired='
                    f'{membership and membership.ever_activated})'
                )
            is_activated = True
        else:
            is_activated = True
    else:
        membership = get_device_membership(device_id)
        if not membership or not membership.is_active:
            state.activation_cached = False
            return _ERR_NOT_ACTIVATED, (
                f'IMEI={imei} not activated (no owner binding, expired='
                f'{membership and membership.ever_activated})'
            )
        is_activated = True

    # ── 激活状态缓存 ──
    state.activation_cached = True
    state.activation_checked_at = time.monotonic()
    jitter_percent = max(
        0, min(100, int(current_app.config.get('RELAY_ACTIVATION_CACHE_JITTER_PERCENT', 10)))
    )
    jitter = cache_ttl * jitter_percent / 100.0
    state.activation_cache_ttl = max(0.0, cache_ttl + random.uniform(-jitter, jitter))

    # ── 写入测量数据 ──
    response = _write_measurement(device_id, imei, packet)
    action = 'written' if response is None else f'rejected_{response.hex()}'
    return response, action


def _write_measurement(device_id: int, imei: str, packet: ParsedTcpPacket) -> Optional[bytes]:
    """将一个已通过 TCP 外层校验的测量帧写入可靠存储链路。

    修改时间：2026-07-14  修改原因：明确 SQLite、MySQL、Redis 的真实先后和职责。
    parse_measurement 再把 11 字节帧转成值/设备码/单位码；运行会话来自 MySQL；
    append_measurement_packets 首先提交原始点到会话 SQLite。成功后更新 MySQL 中的
    record_count、时间范围等基础元数据，最后写 Redis 实时缓存并通知看板。

    Returns:
        None 表示成功，bytes 表示错误响应码。
    """
    active_session = None
    try:
        active_session = get_running_session(device_id)
        if active_session:
            session_management_cache.record_outcome(active_session.id, received=1)

        # 解析测量数据
        measurement, err = parse_measurement(packet.measurement_hex)
        if measurement is None:
            # 帧已通过校验，理论上不会解析失败；遇到时记录日志但不返回错误给客户端
            logging.getLogger(__name__).error(
                f'TCP relay parse_measurement failed after checksum OK: {err}, hex={packet.measurement_hex}'
            )
            if active_session:
                session_management_cache.record_outcome(active_session.id, abnormal=1)
            return None  # 静默忽略

        # 频率限制检查
        from upload_rate_limit import check_device_limit
        owner_binding = DeviceBinding.query.filter_by(
            device_id=device_id, is_owner=True, is_deleted=False
        ).first()
        _owner_uid = owner_binding.user_id if owner_binding else None
        _allowed, _retry_ms = check_device_limit(imei, _owner_uid)
        if not _allowed:
            logging.getLogger(__name__).debug(
                f'TCP relay rate limited: IMEI={imei}, retry_after_ms={_retry_ms}'
            )
            if active_session:
                session_management_cache.record_outcome(active_session.id, rejected=1)
            return None  # 频率限制：静默忽略

        if not active_session:
            logging.getLogger(__name__).info(
                f'TCP relay discarded because measurement is not running: IMEI={imei}, device_id={device_id}'
            )
            return _ERR_NOT_MEASURING

        device = db.session.get(Device, device_id)
        if not device:
            return _ERR_NOT_REGISTERED
        packet_time = datetime.now(timezone.utc).replace(tzinfo=None)

        # TCP 中转必须与 HTTP 中转使用同一条可靠存储链路。SQLite 提交成功
        # 后才更新关系库计数和实时缓存，避免页面有实时值但报告数据库为空。
        append_result = append_measurement_packets(
            session=active_session,
            device=device,
            packets=[{
                'measured_at': packet_time,
                'value': measurement.value,
                'show_value': measurement.show_value,
                'device_code': measurement.device_code,
                'unit_code': measurement.unit_code,
                'decimal_places': measurement.decimal_places,
                'payload_hex': packet.measurement_hex,
                'raw_packet_hex': measurement.raw_hex,
            }],
            batch_id=f'tcp-{imei}-{time.time_ns()}-{uuid.uuid4().hex[:12]}',
            producer_device_id=imei,
            source_type='relay',
        )
        # 与 HTTP 中转一致：高频路径不逐包提交 MySQL，累计计数由 Redis 会话
        # 管理对象提供，结束/封存时从 SQLite 一次性同步基础元数据。

        upsert_live_session(
            device=device,
            user_id=active_session.user_id,
            report_id=active_session.uid,
            report_name=active_session.report_name or '',
            status='running',
            packets=[{
                'Time': packet_time.strftime('%Y-%m-%d %H:%M:%S'),
                'TimeIso': packet_time.isoformat(),
                'Value': measurement.value,
                'ShowValue': measurement.show_value,
                'DeviceCode': measurement.device_code,
                'UnitCode': measurement.unit_code,
                'DecimalPlaces': measurement.decimal_places,
                'PayloadHex': packet.measurement_hex,
                'RawPacketHex': measurement.raw_hex,
            }],
            source_type='relay',
        )

        # 通知看板用户
        affected_user_ids = get_device_binding_user_ids(device_id)
        notify_dashboard_users(affected_user_ids)

        return None  # SQLite 已提交成功，不返回任何数据

    except Exception as e:
        db.session.rollback()
        if active_session:
            try:
                session_management_cache.record_outcome(active_session.id, failed=1)
            except Exception:
                pass
        logging.getLogger(__name__).exception(
            f'TCP relay write failed: IMEI={imei}, error={e}'
        )
        return _ERR_DB_FAILURE


# ─── 连接处理 ──────────────────────────────────────────────────────────────────

def handle_client_connection(conn: socket.socket, addr: tuple, app):
    """处理单个 TCP 客户端连接（在独立线程中运行）。

    对一个连接持续读取数据、解析、入库，直到连接关闭。
    """
    state = TcpConnState(addr=addr, buffer=bytearray())
    log = logging.getLogger(__name__)
    log.info(f'TCP relay connection established: {addr}')

    conn.settimeout(30.0)  # 30秒无数据则超时断开

    try:
        while True:
            try:
                chunk = conn.recv(4096)
            except socket.timeout:
                log.info(f'TCP relay connection timeout: {addr}')
                break
            except ConnectionResetError:
                log.info(f'TCP relay connection reset: {addr}')
                break

            if not chunk:
                log.info(f'TCP relay connection closed by peer: {addr}')
                break

            # 修改时间：2026-07-14  修改原因：标出中转设备网络数据的实际接收点。
            # recv 的 chunk 只是 TCP 字节流片段，先追加到连接独立 buffer；只有
            # try_parse_tcp_packet 返回完整包才进入设备/激活/会话和存储处理。
            state.buffer.extend(chunk)

            # 持续从缓冲区中解析数据包
            with app.app_context():
                while len(state.buffer) > 0:
                    packet, consumed, err_msg = try_parse_tcp_packet(state.buffer)

                    if packet is None:
                        if consumed == 0:
                            # 数据不够，等待更多数据
                            break
                        elif consumed > 0:
                            # 跳过无效字节并在调试级别记录
                            if err_msg:
                                log.debug(f'TCP relay skip {consumed} bytes: {err_msg}, addr={addr}')
                            del state.buffer[:consumed]
                            continue
                    else:
                        # 解析成功，处理数据包
                        try:
                            response, action = _process_valid_packet(packet, state)
                        except Exception as exc:
                            # 注册、绑定和激活查询也可能因为数据库连接抖动等原因失败。
                            # 不能让异常逃到连接外层后直接断开，否则中转设备会把 RST/EOF
                            # 误认为“成功无响应”，最终形成既无错误提示也无数据的假成功。
                            db.session.rollback()
                            response = _ERR_DB_FAILURE
                            action = 'processing_failed'
                            log.exception(
                                'TCP relay packet processing failed: IMEI=%s, addr=%s, error=%s',
                                packet.imei,
                                addr,
                                exc,
                            )
                        log.info(
                            f'TCP relay packet: IMEI={packet.imei}, hex={packet.measurement_hex}, '
                            f'action={action}, addr={addr}'
                        )

                        if response is not None:
                            # 发送错误响应
                            try:
                                conn.sendall(response)
                                log.warning(
                                    f'TCP relay error response: 0x{response.hex()}, IMEI={packet.imei}, '
                                    f'addr={addr}'
                                )
                            except Exception as e:
                                log.error(f'TCP relay send error response failed: {e}')

                        # 从缓冲区移除已处理的数据
                        del state.buffer[:consumed]

    except Exception as e:
        log.exception(f'TCP relay connection error: {addr}, {e}')
    finally:
        try:
            conn.close()
        except Exception:
            pass
        active_connections = _change_active_connections(-1)
        log.info(
            f'TCP relay connection closed: {addr}, duration={time.time() - state.created_at:.1f}s, '
            f'active={active_connections}'
        )


# ─── 服务器状态管理 ────────────────────────────────────────────────────────────

tcp_server_state: dict = {
    'running': False,
    'server_socket': None,
    'server_thread': None,
    'active_connections': 0,
    'start_time': None,
    'connection_slots': None,
}
_active_connections_lock = threading.Lock()


def _change_active_connections(delta: int) -> int:
    with _active_connections_lock:
        tcp_server_state['active_connections'] = max(
            0, int(tcp_server_state['active_connections']) + int(delta)
        )
        return tcp_server_state['active_connections']


def start_tcp_relay_server(app, host: str = '0.0.0.0', port: int = 5001):
    """启动 TCP 中转设备接入服务器。

    在独立守护线程中监听 TCP 端口，为每个连接创建独立处理线程。
    """
    if tcp_server_state['running']:
        app.logger.warning('TCP relay server is already running')
        return

    log = app.logger

    try:
        server_socket = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        server_socket.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        server_socket.bind((host, port))
        server_socket.listen(128)
        server_socket.settimeout(1.0)  # 允许定期检查停止信号
    except OSError as e:
        log.error(f'TCP relay server failed to bind {host}:{port}: {e}')
        return

    tcp_server_state['running'] = True
    tcp_server_state['server_socket'] = server_socket
    tcp_server_state['start_time'] = time.time()
    max_connections = max(1, int(app.config.get('RELAY_MAX_CONNECTIONS', 200)))
    connection_slots = threading.BoundedSemaphore(max_connections)
    tcp_server_state['connection_slots'] = connection_slots

    def _run_client(conn, addr):
        try:
            handle_client_connection(conn, addr, app)
        finally:
            connection_slots.release()

    def _accept_loop():
        log.info(f'TCP relay server started on {host}:{port}')
        while tcp_server_state['running']:
            try:
                conn, addr = server_socket.accept()
            except socket.timeout:
                continue
            except OSError:
                if tcp_server_state['running']:
                    log.exception('TCP relay server accept error')
                break

            if not connection_slots.acquire(blocking=False):
                log.warning(f'TCP relay connection limit reached; rejected {addr}')
                try:
                    # 连接容量耗尽也应返回协议错误，避免客户端只看到 EOF/RST 后
                    # 将本次提交误判成“成功无响应”。
                    conn.sendall(_ERR_DB_FAILURE)
                except OSError:
                    pass
                try:
                    conn.close()
                except OSError:
                    pass
                continue

            _change_active_connections(1)
            client_thread = threading.Thread(
                target=_run_client,
                args=(conn, addr),
                daemon=True,
                name=f'tcp-relay-{addr}',
            )
            client_thread.start()

        try:
            server_socket.close()
        except Exception:
            pass
        log.info('TCP relay server stopped')

    server_thread = threading.Thread(
        target=_accept_loop, daemon=True, name='tcp-relay-accept'
    )
    server_thread.start()
    tcp_server_state['server_thread'] = server_thread


def stop_tcp_relay_server():
    """停止 TCP 中转设备接入服务器。"""
    tcp_server_state['running'] = False
    sock = tcp_server_state.get('server_socket')
    if sock:
        try:
            sock.close()
        except Exception:
            pass


def setup_imei_warning_logger(app):
    """配置 IMEI 警告专用日志记录器。"""
    import os
    from logging.handlers import RotatingFileHandler

    log_dir = os.path.join(app.config['BASE_DIR'], 'logs')
    os.makedirs(log_dir, exist_ok=True)

    imei_log_file = os.path.join(log_dir, 'imei_warning.log')
    formatter = logging.Formatter(
        '[%(asctime)s] %(levelname)s: %(message)s',
        datefmt='%Y-%m-%d %H:%M:%S'
    )
    handler = RotatingFileHandler(
        imei_log_file, maxBytes=10 * 1024 * 1024, backupCount=10, encoding='utf-8'
    )
    handler.setFormatter(formatter)
    handler.setLevel(logging.WARNING)

    _imei_warn_logger.setLevel(logging.WARNING)
    _imei_warn_logger.addHandler(handler)
    _imei_warn_logger.propagate = False  # 不传播到根 logger，避免重复

    app.logger.info(f'IMEI warning logger initialized: {imei_log_file}')
