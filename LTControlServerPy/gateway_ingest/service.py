from datetime import datetime, timezone
import hashlib
import threading
import redis
from flask import has_app_context
from flask import current_app
from models.device import Device, DeviceBinding
from models.user import User
from dashboard.live_cache import upsert_live_session
from dashboard.realtime import notify_dashboard_users
from dashboard.measurement_session import get_running_session
from i18n import device_message
from membership.service import get_device_membership
from .parser import parse_payload_hex, parse_measurement
from .security import verify_signature
from storage.measurement_records import append_measurement_packets
from storage.session_management_cache import session_management_cache
from storage.sqlite_session_store import get_session_data_store
from storage.distributed_write_queue import (
    WriteQueueFull,
    WriteQueueTimeout,
    WriteQueueUnavailable,
)
from redis_support import get_redis_client

_replay_lock = threading.Lock()
_recent_signatures = {}
MAX_REPLAY_SIGNATURES = 10000


class RelayIngestService:
    """HTTP 中转上报的业务编排器。

    修改时间：2026-07-14  修改原因：增加从接收、解析到三类存储的完整阅读导航。
    顺序为：校验时间戳/HMAC/重放 -> 解析 11 字节帧 -> 查询 MySQL 中的设备、绑定、
    激活与运行会话 -> 原始测量点提交到会话 SQLite -> 更新 MySQL 会话计数/时间范围 ->
    写 Redis 实时热缓存 -> 通知看板。SQLite 提交失败时不会制造 Redis“幽灵实时值”。
    """
    def __init__(self, shared_secret: str):
        self._shared_secret = shared_secret

    def ingest(self, hardware_id: str, payload_hex: str, timestamp: str, signature: str):
        # 输入仍是中转设备发来的原始 hex；先完成安全校验，再接触设备和会话数据。
        # 修改时间：2026-05-31  修改原因：先校验 HEX 有效性，避免 bytes.fromhex 抛异常导致 500
        try:
            payload_bytes = bytes.fromhex(payload_hex) if payload_hex else b''
        except ValueError:
            return False, 'invalid hex payload', None
        if not _validate_timestamp(timestamp):
            return False, 'timestamp out of tolerance', None
        if not verify_signature(payload_bytes, timestamp, signature, self._shared_secret):
            return False, 'signature verify failed', None
        # 修改时间：2026-05-31  修改原因：仅在签名验证通过后记录重放，避免恶意请求污染重放缓存
        try:
            is_replay = _is_replay(hardware_id, signature)
        except RuntimeError as exc:
            current_app.logger.warning(
                'Relay replay coordination unavailable hardware_id=%s error=%s',
                hardware_id,
                exc,
            )
            return False, 'coordination unavailable; retry upload', None

        parsed = parse_payload_hex(payload_hex)
        # 修改时间：2026-05-31  修改原因：协议要求帧格式/校验和必须通过后才允许写入业务数据
        if not parsed.parse_ok:
            # HTTP 上报的 hardware_id 独立于测量帧；签名已验证后，可以安全地把
            # 畸形帧计入该设备当前测试的异常数量。
            malformed_device = Device.query.filter_by(
                hardware_id=hardware_id,
                is_deleted=False,
            ).first()
            malformed_session = (
                get_running_session(malformed_device.id) if malformed_device else None
            )
            if malformed_session:
                session_management_cache.record_outcome(
                    malformed_session.id,
                    received=1,
                    abnormal=1,
                )
            return False, f'invalid relay frame: {parsed.message}', None
        # 修改时间：2026-05-28  修改原因：设备未绑定时拒绝上传，返回英文错误
        device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
        if not device:
            return False, 'device hardware id not registered', None
        binding_exists = DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False).first()
        if not binding_exists:
            return False, 'device not bound to any user account', None

        # 修改时间：2026-06-12  修改原因：数据看板恢复设备级激活，上传准入按设备激活状态判断
        owner_binding = DeviceBinding.query.filter_by(
            device_id=device.id, is_owner=True, is_deleted=False
        ).first()
        if owner_binding:
            owner_user = User.query.filter_by(id=owner_binding.user_id, is_deleted=False).first()
            if not (owner_user and owner_user.is_admin):
                membership = get_device_membership(device.id)
                if not membership or not membership.is_active:
                    ever_activated = membership and membership.ever_activated
                    if ever_activated:
                        return False, device_message('device.activation.expired'), None
                    return False, device_message('device.activation.required'), None

        # 修改时间：2026-06-12  修改原因：无 owner 绑定的异常数据仍按设备激活状态保护
        if not owner_binding:
            membership = get_device_membership(device.id)
            if not membership or not membership.is_active:
                ever_activated = membership and membership.ever_activated
                if ever_activated:
                    return False, device_message('device.activation.expired'), None
                return False, device_message('device.activation.required'), None

        # 只有处于运行状态的测试才出现在管理员“连接设备”页面；从这里开始统计
        # 本次测试收到的包及拒绝、失败、异常结果。
        active_session = get_running_session(device.id)
        if active_session:
            session_management_cache.record_outcome(active_session.id, received=1)

        # 修改时间：2026-06-02  修改原因：对中转设备按 hardware_id 检查频率限制，限制値取归属用户配置
        from upload_rate_limit import check_device_limit
        _owner_uid = owner_binding.user_id if owner_binding else None
        try:
            _allowed, _retry_ms = check_device_limit(hardware_id, _owner_uid)
        except RuntimeError as exc:
            current_app.logger.warning(
                'Relay rate-limit coordination unavailable hardware_id=%s error=%s',
                hardware_id,
                exc,
            )
            return False, 'coordination unavailable; retry upload', None
        if not _allowed:
            if active_session:
                session_management_cache.record_outcome(active_session.id, rejected=1)
            return False, device_message('device.rate_limited', retry_ms=_retry_ms), None

        # MySQL 中的 MonitorMeasurementSession 是采集状态闸门。未开始远程采集时，
        # 合法上报也会被丢弃，既不创建 SQLite 测量点，也不写 Redis。
        if not active_session:
            if is_replay:
                return False, 'replay detected', None
            return True, 'discarded: measurement is not running', None
        batch_id = f'relay-{hardware_id}-{signature}'
        if is_replay:
            previous = get_session_data_store().get_batch_result(active_session.id, batch_id)
            if previous is not None:
                return True, 'duplicate batch already committed', None
            session_management_cache.record_outcome(active_session.id, rejected=1)
            return False, 'replay detected', None

        measurement, _err = parse_measurement(payload_hex)
        if measurement is not None:
            packet_time = datetime.now(timezone.utc).replace(tzinfo=None)
            # 修改时间：2026-07-14  修改原因：强调可靠存储顺序。
            # append_measurement_packets 将结构化测量点交给“每会话一份”的 SQLite。
            # 只有 SQLite 事务提交成功，才更新 MySQL 基础元数据和 Redis 实时缓存；
            # Redis 只是短期加速层，失败不会撤销已经持久化的正式数据。
            try:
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
                        'payload_hex': payload_hex,
                        'raw_packet_hex': measurement.raw_hex,
                    }],
                    batch_id=batch_id,
                    producer_device_id=hardware_id,
                    source_type='relay',
                )
            except (WriteQueueFull, WriteQueueTimeout, WriteQueueUnavailable) as exc:
                session_management_cache.record_outcome(active_session.id, failed=1)
                current_app.logger.warning(
                    'Relay writer backpressure hardware_id=%s session_id=%s error=%s',
                    hardware_id,
                    active_session.id,
                    exc,
                )
                return False, 'writer busy; retry upload', None
            except Exception:
                session_management_cache.record_outcome(active_session.id, failed=1)
                current_app.logger.exception(
                    'Relay SQLite commit failed hardware_id=%s session_id=%s',
                    hardware_id,
                    active_session.id,
                )
                return False, 'durable storage unavailable; retry upload', None
            # 高频中转请求不再逐包 UPDATE/COMMIT MySQL。累计数量由每测试一个的
            # Redis management 对象实时维护，结束/封存时再从 SQLite 一次性校准
            # MonitorMeasurementSession 与 DeviceStreamMeta。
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
                    'PayloadHex': payload_hex,
                    'RawPacketHex': measurement.raw_hex,
                }],
                source_type='relay',
            )
        else:
            session_management_cache.record_outcome(active_session.id, abnormal=1)

        # 热缓存仅用于实时页面，正式原始数据已在上方提交到会话 SQLite。
        affected_user_ids = [
            b.user_id for b in DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False).all()
        ]
        notify_dashboard_users(affected_user_ids)
        return True, 'cached', None


def _validate_timestamp(timestamp: str, tolerance_sec: int = 120):
    try:
        # accept "Z" format
        ts = timestamp.replace('Z', '+00:00')
        dt = datetime.fromisoformat(ts)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        delta = abs((datetime.now(timezone.utc) - dt.astimezone(timezone.utc)).total_seconds())
        return delta <= tolerance_sec
    except Exception:
        return False


def _is_replay(hardware_id: str, signature: str, ttl_sec: int = 300,
               max_entries: int = MAX_REPLAY_SIGNATURES):
    if has_app_context():
        redis_url = (current_app.config.get('REDIS_URL') or '').strip()
        if redis_url:
            digest = hashlib.sha256(
                f'{hardware_id}:{signature}'.encode('utf-8')
            ).hexdigest()
            try:
                client = get_redis_client(
                    redis_url,
                    profile='coordination',
                    socket_timeout=2,
                    max_connections=int(current_app.config.get('REDIS_MAX_CONNECTIONS', 500)),
                )
                inserted = client.set(
                    f'lt:relay:replay:{digest}', '1', nx=True, ex=max(1, ttl_sec)
                )
                return not bool(inserted)
            except redis.RedisError:
                if current_app.config.get('DISTRIBUTED_COORDINATION_REQUIRED'):
                    raise RuntimeError('Redis replay protection is unavailable')
    now = datetime.now(timezone.utc).timestamp()
    key = f'{hardware_id}:{signature}'
    with _replay_lock:
        expired = [k for k, t in _recent_signatures.items() if now - t > ttl_sec]
        for k in expired:
            _recent_signatures.pop(k, None)
        if key in _recent_signatures:
            return True
        _recent_signatures[key] = now
        while len(_recent_signatures) > max_entries:
            oldest_key = next(iter(_recent_signatures))
            _recent_signatures.pop(oldest_key, None)
    return False
