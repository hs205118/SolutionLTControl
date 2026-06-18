from datetime import datetime, timezone
import threading
from extensions import db
from models.device import Device, DeviceBinding, DeviceStreamMeta, RelayIngressRecord
from models.measurement import MeasurementData
from models.user import User
from dashboard.realtime import notify_dashboard_users
from dashboard.measurement_session import apply_measurement_to_session, get_running_session
from i18n import device_message
from membership.service import get_device_membership
from .parser import parse_payload_hex, parse_measurement
from .security import verify_signature

_replay_lock = threading.Lock()
_recent_signatures = {}
MAX_REPLAY_SIGNATURES = 10000


class RelayIngestService:
    def __init__(self, shared_secret: str):
        self._shared_secret = shared_secret

    def ingest(self, hardware_id: str, payload_hex: str, timestamp: str, signature: str):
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
        if _is_replay(hardware_id, signature):
            return False, 'replay detected', None

        parsed = parse_payload_hex(payload_hex)
        # 修改时间：2026-05-31  修改原因：协议要求帧格式/校验和必须通过后才允许写入业务数据
        if not parsed.parse_ok:
            return False, f'invalid relay frame: {parsed.message}', None
        # 修改时间：2026-05-28  修改原因：设备未绑定时拒绝上传，返回英文错误
        device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
        if not device:
            return False, 'device hardware id not registered', None
        binding_exists = DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False).first()
        if not binding_exists:
            return False, 'device not bound to any user account', None

        # 修改时间：2026-06-12  修改原因：监听看板恢复设备级激活，上传准入按设备激活状态判断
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

        # 修改时间：2026-06-02  修改原因：对中转设备按 hardware_id 检查频率限制，限制値取归属用户配置
        from upload_rate_limit import check_device_limit
        _owner_uid = owner_binding.user_id if owner_binding else None
        _allowed, _retry_ms = check_device_limit(hardware_id, _owner_uid)
        if not _allowed:
            return False, device_message('device.rate_limited', retry_ms=_retry_ms), None

        active_session = get_running_session(device.id)
        if not active_session:
            return True, 'discarded: measurement is not running', None

        record = RelayIngressRecord(
            device_id=device.id,
            session_id=active_session.id,
            hardware_id=hardware_id,
            payload_hex=payload_hex,
            parse_ok=parsed.parse_ok,
            parse_message=parsed.message,
        )
        db.session.add(record)

        stream_meta = DeviceStreamMeta.query.filter_by(device_id=device.id, is_deleted=False).first()
        if stream_meta:
            now = datetime.now(timezone.utc)
            stream_meta.last_data_time = now
            if not stream_meta.first_data_time:
                stream_meta.first_data_time = now
            stream_meta.total_packets = (stream_meta.total_packets or 0) + 1

        if parsed.parse_ok:
            measurement, _err = parse_measurement(payload_hex)
            if measurement is not None:
                md = MeasurementData(
                    device_id=device.id,
                    session_id=active_session.id,
                    business_device_id=device.business_device_id,
                    device_code=measurement.device_code,
                    unit_code=measurement.unit_code,
                    value=measurement.value,
                    show_value=measurement.show_value,
                    decimal_places=measurement.decimal_places,
                    measured_at=datetime.now(timezone.utc),
                    source='relay',
                    raw_packet_hex=measurement.raw_hex,
                )
                db.session.add(md)
                apply_measurement_to_session(active_session, measurement.value)

        db.session.commit()
        # 修改时间：2026-06-01  修改原因：中转数据入库后通知所有绑定用户看板，改为事件驱动实时推送
        affected_user_ids = [
            b.user_id for b in DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False).all()
        ]
        notify_dashboard_users(affected_user_ids)
        return True, 'ingested', record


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
