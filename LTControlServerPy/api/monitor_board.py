import csv
import io
from datetime import datetime, timezone
import uuid

from flask import Blueprint, Response, current_app, g, jsonify, request

from extensions import db
from dashboard.realtime import get_admin_revision, get_user_revision, notify_dashboard_users
from dashboard.monitor_snapshot_cache import (
    get_monitor_snapshot_cache,
    set_monitor_snapshot_cache,
)
from dashboard.live_cache import (
    clear_live_session,
    get_live_session,
    latest_live_packet,
    live_stats,
    serialize_live_session,
    upsert_live_session,
)
from dashboard.measurement_session import (
    OPEN_STATUSES,
    build_session_detail,
    clear_session_detail_cache,
    get_open_session,
    serialize_report,
    serialize_session,
)
from gateway_ingest.parser import parse_measurement
from gateway_ingest.parser import parse_payload_hex
from membership.service import (
    FREE_ACTIVATION_DAYS,
    can_apply_free_activation,
    consume_activation_card_for_device,
    extend_device_membership,
    get_device_membership,
    is_activation_code_enabled,
    membership_status_payload,
    paginate_activation_records,
    resolve_device_for_user,
    revoke_stale_auto_bind_grants,
    serialize_activation_record,
)
from monitor_board_cleanup import (
    clear_rebound_activation_if_stale,
    unbind_monitor_device_binding,
)
from models.device import Device, DeviceBinding, DeviceShareInvitation, DeviceStreamMeta
from models.membership import DeviceMembership, MembershipRecord
from models.measurement import MeasurementReport, MonitorMeasurementSession
from models.user import User
from utils import jwt_required
from storage.measurement_records import (
    append_measurement_packets,
    deterministic_batch_id,
    read_measurement_items,
)
from storage.report_service import seal_session_report, serialize_manifest
from storage.sqlite_session_store import get_session_data_store
from storage.session_management_cache import session_management_cache


monitor_board_bp = Blueprint('monitor_board_api', __name__)


def _current_user():
    return User.query.filter_by(id=g.jwt_user_id, is_deleted=False).first()


def _parse_date_end(value: str):
    if not value:
        return None
    try:
        return datetime.fromisoformat(value.replace('Z', '+00:00'))
    except ValueError:
        try:
            return datetime.strptime(value + ' 23:59:59', '%Y-%m-%d %H:%M:%S')
        except ValueError:
            return None


def _parse_client_datetime(value, fallback):
    def as_utc_naive(dt):
        if dt is None:
            return None
        if dt.tzinfo is None:
            return dt
        return dt.astimezone(timezone.utc).replace(tzinfo=None)

    if not value:
        return as_utc_naive(fallback)
    try:
        return as_utc_naive(datetime.fromisoformat(str(value).replace('Z', '+00:00')))
    except ValueError:
        return as_utc_naive(fallback)


def _build_payload(user: User):
    rows_query = (
        db.session.query(DeviceBinding, Device, User)
        .join(Device, DeviceBinding.device_id == Device.id)
        .join(User, DeviceBinding.user_id == User.id)
        .filter(DeviceBinding.is_deleted == False)
        .filter(Device.is_deleted == False)
        .filter(User.is_deleted == False)
    )
    rows = rows_query.all() if user.is_admin else rows_query.filter(DeviceBinding.user_id == user.id).all()
    device_ids = [device.id for _binding, device, _owner in rows]

    meta_by_device = {}
    latest_by_device = {}
    membership_by_device = {}
    open_session_by_device = {}
    if device_ids:
        meta_by_device = {
            meta.device_id: meta
            for meta in DeviceStreamMeta.query.filter(
                DeviceStreamMeta.device_id.in_(device_ids),
                DeviceStreamMeta.is_deleted == False,
            ).all()
        }
        membership_by_device = {
            row.device_id: row
            for row in DeviceMembership.query.filter(
                DeviceMembership.device_id.in_(device_ids),
                DeviceMembership.is_deleted == False,
            ).all()
        }
        sessions = (
            MonitorMeasurementSession.query.filter(
                MonitorMeasurementSession.device_id.in_(device_ids),
                MonitorMeasurementSession.is_deleted == False,
            )
            .order_by(
                MonitorMeasurementSession.device_id.asc(),
                MonitorMeasurementSession.id.desc(),
            )
            .all()
        )
        seen_latest = set()
        store = get_session_data_store()
        for session in sessions:
            if session.status in OPEN_STATUSES:
                open_session_by_device.setdefault(session.device_id, session)
            if session.device_id in seen_latest:
                continue
            seen_latest.add(session.device_id)
            if not store.has_session(session.id):
                continue
            _first, last_seq = store.get_stream_range(session.id, session.device_id)
            items, _has_more = read_measurement_items(
                session.id,
                session.device_id,
                after_seq=max(0, int(last_seq or 1) - 1),
                limit=1,
            )
            if items:
                latest_by_device[session.device_id] = items[-1]

    now = datetime.now(timezone.utc).replace(tzinfo=None)
    code_enabled = is_activation_code_enabled()
    devices = []
    for binding, device, bound_user in rows:
        meta = meta_by_device.get(device.id)
        latest = latest_by_device.get(device.id)
        last_data_time = meta.last_data_time if meta else None
        last_data_time = _parse_client_datetime(last_data_time, None)
        latest_time = (latest or {}).get('TimeIso')
        latest_time = _parse_client_datetime(latest_time, None)
        if latest_time and (not last_data_time or latest_time > last_data_time):
            last_data_time = latest_time
        activation = membership_status_payload(membership_by_device.get(device.id))
        activation['ActivationCodeEnabled'] = code_enabled
        live_session = get_live_session(device.id)
        live_latest = latest_live_packet(live_session) if live_session else None
        active_session = open_session_by_device.get(device.id)
        try:
            management = (
                session_management_cache.get(active_session.id)
                if active_session else None
            )
        except Exception:
            management = None
        active_payload = None
        if live_session:
            active_payload = serialize_live_session(live_session)
            if active_session and active_session.uid == live_session.get('ReportId'):
                active_payload['SessionId'] = active_session.id
                active_payload['Status'] = active_session.status
                active_payload['RecordCount'] = int(
                    (management or {}).get('record_count')
                    or active_session.record_count
                    or 0
                )
                # PacketCount is cumulative for the whole test. ChartPoints/Data
                # remain the intentionally short Redis real-time window.
                active_payload['PacketCount'] = active_payload['RecordCount']
                active_payload['PausedAt'] = active_session.paused_at.isoformat() if active_session.paused_at else active_payload.get('PausedAt')
                active_payload['EndedAt'] = active_session.ended_at.isoformat() if active_session.ended_at else active_payload.get('EndedAt')
            stat_count = int(
                active_payload.get('RecordCount')
                or active_payload.get('PacketCount')
                or 0
            )
            stat_min = active_payload['MinValue']
            stat_max = active_payload['MaxValue']
            stat_avg = active_payload['AvgValue']
            stat_decimal_places = int(active_payload.get('DecimalPlaces') or 0)
            latest_time = _parse_client_datetime(
                (live_latest or {}).get('TimeIso') if live_latest else live_session.get('UpdatedAt'),
                latest_time,
            )
            if latest_time and (not last_data_time or latest_time > last_data_time):
                last_data_time = latest_time
        elif active_session:
            active_payload = serialize_session(active_session)
            if management:
                active_payload['PacketCount'] = int(management.get('record_count') or 0)
                active_payload['RecordCount'] = active_payload['PacketCount']
            stat_count = int(active_payload['PacketCount'] or 0)
            stat_min = active_payload['MinValue']
            stat_max = active_payload['MaxValue']
            stat_avg = active_payload['AvgValue']
            stat_decimal_places = int(active_payload.get('DecimalPlaces') or 0)
        else:
            stat_count = int(meta.total_packets or 0) if meta else 0
            stat_decimal_places = int((latest or {}).get('DecimalPlaces') or 0)
            stat_min, stat_max, stat_avg = None, None, None
        devices.append({
            'DeviceId': device.id,
            'BindingId': binding.id,
            'BusinessDeviceId': device.business_device_id,
            'Name': device.name,
            'HardwareId': device.hardware_id or '',
            'SourceType': device.source_type,
            'IsOnline': bool(last_data_time and (now - last_data_time).total_seconds() < 60),
            'LastDataTime': last_data_time.isoformat() if last_data_time else None,
            'ShowValue': (live_latest or latest or {}).get('ShowValue'),
            'DeviceCode': (live_latest or latest or {}).get('DeviceCode'),
            'UnitCode': (live_latest or latest or {}).get('UnitCode'),
            'TotalPackets': stat_count,
            'PacketCount': stat_count,
            'MinValue': stat_min,
            'MaxValue': stat_max,
            'AvgValue': stat_avg,
            'DecimalPlaces': stat_decimal_places,
            'BindTime': binding.create_date_time.isoformat() if binding.create_date_time else None,
            'IsOwner': bool(binding.is_owner),
            'CanDownload': bool(binding.can_download),
            'CanMeasure': bool(binding.can_measure),
            'CanDelete': bool(binding.can_delete),
            'Activation': activation,
            'ActiveMeasurement': active_payload if (live_session or active_session) else None,
            'BoundUser': {
                'LoginName': bound_user.login_name,
                'RealName': bound_user.real_name or bound_user.login_name,
            } if user.is_admin else None,
        })
    return {'Devices': devices, 'ServerTime': now.isoformat(), 'IsAdmin': bool(user.is_admin)}


def _user_device_access(user: User, device_id: int):
    device = Device.query.filter_by(id=device_id, is_deleted=False).first()
    if not device:
        return None, None
    if user.is_admin:
        return device, None
    binding = DeviceBinding.query.filter_by(user_id=user.id, device_id=device_id, is_deleted=False).first()
    if not binding:
        return None, None
    return device, binding


def _resolve_device_from_request(user: User, data: dict):
    device_id = data.get('DeviceId') or data.get('device_id')
    business_device_id = (data.get('BusinessDeviceId') or data.get('business_device_id') or '').strip()
    if device_id:
        try:
            return (*_user_device_access(user, int(device_id)), None)
        except (TypeError, ValueError):
            return None, None, '设备ID无效'
    if business_device_id:
        device = Device.query.filter_by(business_device_id=business_device_id, is_deleted=False).first()
        if not device:
            return None, None, '设备不存在或无权限'
        return (*_user_device_access(user, device.id), None)
    return None, None, '请选择设备'


def _resolve_local_binding_from_request(user: User, data: dict):
    business_device_id = (
        data.get('BusinessDeviceId') or data.get('business_device_id') or ''
    ).strip()
    hardware_id = (
        data.get('HardwareId') or data.get('hardware_id') or ''
    ).strip()

    query = Device.query.filter_by(source_type='local', is_deleted=False)
    device = None
    if business_device_id:
        device = query.filter_by(business_device_id=business_device_id).first()
    if not device and hardware_id:
        device = query.filter_by(hardware_id=hardware_id).first()
    if not device:
        return None, None

    binding_query = DeviceBinding.query.filter_by(
        device_id=device.id,
        is_deleted=False,
    )
    if not user.is_admin:
        binding_query = binding_query.filter_by(user_id=user.id)
    binding = binding_query.first()
    return device, binding


def _session_access(user: User, session_id: int):
    session = MonitorMeasurementSession.query.filter_by(id=session_id, is_deleted=False).first()
    if not session:
        return None, None, None
    device, binding = _user_device_access(user, session.device_id)
    if not device:
        return None, None, None
    return session, device, binding


def _live_session_matches_db_session(live_session, session: MonitorMeasurementSession) -> bool:
    if not live_session or not session:
        return False
    return live_session.get('ReportId') == session.uid


def _apply_live_stats_to_session(session: MonitorMeasurementSession, live_session) -> None:
    if not _live_session_matches_db_session(live_session, session):
        return
    stats = live_stats(live_session)
    session.record_count = max(
        int(session.record_count or 0),
        int(stats.get('PacketCount') or 0),
    )


def _sync_durable_count(session: MonitorMeasurementSession, device: Device, count: int) -> None:
    """Persist low-frequency summary metadata after an active test stops."""
    durable_count = max(0, int(count or 0))
    session.record_count = durable_count
    stream_meta = DeviceStreamMeta.query.filter_by(
        device_id=device.id, is_deleted=False,
    ).first()
    if stream_meta:
        stream_meta.total_packets = durable_count
        if session.started_at and not stream_meta.first_data_time:
            stream_meta.first_data_time = session.started_at
        stream_meta.last_data_time = session.last_data_time or datetime.now(timezone.utc)
        stream_meta.update_date_time = datetime.now(timezone.utc)


def _management_record_count(session: MonitorMeasurementSession, fallback: int = 0) -> int:
    try:
        management = session_management_cache.get(session.id)
    except Exception:
        management = None
    if management is None:
        return max(int(session.record_count or 0), int(fallback or 0))
    return max(int(management.get('record_count') or 0), int(fallback or 0))


@monitor_board_bp.route('/snapshot', methods=['GET'])
@jwt_required
def snapshot():
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    revision = get_admin_revision() if user.is_admin else get_user_revision(user.id)
    cached = get_monitor_snapshot_cache(user.id, user.is_admin, revision)
    if cached is not None:
        return jsonify(Success=True, Data=cached)
    db.session.expire_all()
    payload = _build_payload(user)
    set_monitor_snapshot_cache(user.id, user.is_admin, revision, payload)
    return jsonify(Success=True, Data=payload)


@monitor_board_bp.route('/measurement/active/<int:device_id>', methods=['GET'])
@jwt_required
def measurement_active(device_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    device, _binding = _user_device_access(user, device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403
    session = get_open_session(device_id)
    payload = serialize_session(session)
    if session and payload:
        payload['PacketCount'] = _management_record_count(
            session, int(payload.get('PacketCount') or 0)
        )
        payload['RecordCount'] = payload['PacketCount']
    return jsonify(Success=True, Data=payload)


@monitor_board_bp.route('/measurement/detail/<int:session_id>', methods=['GET'])
@jwt_required
def measurement_detail(session_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    session, device, _binding = _session_access(user, session_id)
    if not session or not device or session.status == 'discarded':
        return jsonify(Success=False, Message='测量不存在或无权限'), 404
    live_session = get_live_session(device.id)
    if _live_session_matches_db_session(live_session, session):
        detail = serialize_live_session(live_session)
        window_count = int(detail.get('PacketCount') or 0)
        cumulative_count = _management_record_count(session, window_count)
        detail['WindowPacketCount'] = window_count
        detail['PacketCount'] = cumulative_count
        detail['RecordCount'] = cumulative_count
        detail['Report'] = {
            'SessionId': session.id,
            'SessionUid': session.uid,
            'IsLive': True,
            'DeviceId': device.id,
            'UserId': session.user_id,
            'SourceType': session.source_type,
            'ReportName': session.report_name or detail.get('ReportName') or '',
            'Status': session.status,
            'StartedAt': detail.get('StartedAt'),
            'PausedAt': session.paused_at.isoformat() if session.paused_at else detail.get('PausedAt'),
            'EndedAt': session.ended_at.isoformat() if session.ended_at else detail.get('EndedAt'),
            'SavedAt': None,
            'PacketCount': detail.get('PacketCount') or 0,
            'MinValue': detail.get('MinValue'),
            'MaxValue': detail.get('MaxValue'),
            'AvgValue': detail.get('AvgValue'),
            'DecimalPlaces': detail.get('DecimalPlaces') or 0,
            'DeviceName': device.name,
            'HardwareId': device.hardware_id or '',
        }
        detail['Total'] = detail.get('PacketCount') or 0
        detail['DeviceName'] = device.name
        detail['HardwareId'] = device.hardware_id or ''
        return jsonify(Success=True, **detail)
    detail = build_session_detail(session)
    return jsonify(Success=True, **detail)


@monitor_board_bp.route('/measurement/start', methods=['POST'])
@jwt_required
def measurement_start():
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    data = request.get_json(silent=True) or {}
    device, binding, err = _resolve_device_from_request(user, data)
    if err or not device:
        return jsonify(Success=False, Message=err or '设备不存在或无权限'), 403
    if binding and not binding.can_measure:
        return jsonify(Success=False, Message='无测量权限'), 403
    if device.source_type != 'relay':
        return jsonify(Success=False, Message='本地连接同步设备只能在本地连接页签进行测量'), 400
    membership = get_device_membership(device.id)
    if not user.is_admin and (not membership or not membership.is_active):
        return jsonify(Success=False, Message='请先执行激活操作'), 400

    open_session = get_open_session(device.id)
    if open_session:
        if open_session.status == 'ended':
            return jsonify(Success=False, Message='上一次测量已结束，请先保存或放弃'), 400
        if open_session.status == 'paused':
            open_session.status = 'running'
            open_session.paused_at = None
            open_session.update_date_time = datetime.now(timezone.utc)
            db.session.commit()
        return jsonify(Success=True, Message='测量已启动', Data=serialize_session(open_session))

    now = datetime.now(timezone.utc).replace(tzinfo=None)
    stream_meta = DeviceStreamMeta.query.filter_by(device_id=device.id, is_deleted=False).first()
    if not stream_meta:
        stream_meta = DeviceStreamMeta(
            device_id=device.id,
            stream_id=f"stream-{uuid.uuid4().hex[:24]}",
            total_packets=0,
        )
        db.session.add(stream_meta)
    stream_meta.total_packets = 0
    stream_meta.update_date_time = now
    session = MonitorMeasurementSession(
        device_id=device.id,
        user_id=user.id,
        source_type='relay',
        status='running',
        started_at=now,
    )
    db.session.add(session)
    # 测量启动即创建会话 SQLite。目录月份以首次创建（started_at）为准，
    # 即使测量跨月或服务重启，后续数据和封存版本仍保留在同一目录。
    db.session.flush()
    store = get_session_data_store()
    try:
        store.ensure_session(session.id, {
            'session_id': session.id,
            'test_name': '',
            'start_time_ms': int(now.replace(tzinfo=timezone.utc).timestamp() * 1000),
            'created_at': now.replace(tzinfo=timezone.utc).isoformat(),
            'status': 'RUNNING',
        })
        db.session.commit()
    except Exception:
        current_app.logger.exception(
            'Failed to initialize measurement SQLite session_id=%s', session.id
        )
        store.discard(session.id)
        db.session.rollback()
        return jsonify(Success=False, Message='报告数据库创建失败，请稍后重试'), 503
    return jsonify(Success=True, Message='测量已启动', Data=serialize_session(session))


@monitor_board_bp.route('/measurement/pause', methods=['POST'])
@jwt_required
def measurement_pause():
    user = _current_user()
    data = request.get_json(silent=True) or {}
    session_id = data.get('SessionId') or data.get('session_id')
    if not user or not session_id:
        return jsonify(Success=False, Message='会话不存在'), 400
    session, _device, binding = _session_access(user, int(session_id))
    if not session:
        return jsonify(Success=False, Message='会话不存在或无权限'), 404
    if binding and not binding.can_measure:
        return jsonify(Success=False, Message='无测量权限'), 403
    if session.status != 'running':
        return jsonify(Success=False, Message='只有运行中的测量可以暂停'), 400
    session.status = 'paused'
    session.paused_at = datetime.now(timezone.utc)
    session.update_date_time = session.paused_at
    live_session = get_live_session(session.device_id)
    if _live_session_matches_db_session(live_session, session):
        upsert_live_session(
            device=_device,
            user_id=session.user_id,
            report_id=session.uid,
            report_name=session.report_name or '',
            status='paused',
            packets=[],
            source_type=session.source_type or 'relay',
        )
    db.session.commit()
    return jsonify(Success=True, Message='测量已暂停', Data=serialize_session(session))


@monitor_board_bp.route('/measurement/resume', methods=['POST'])
@jwt_required
def measurement_resume():
    user = _current_user()
    data = request.get_json(silent=True) or {}
    session_id = data.get('SessionId') or data.get('session_id')
    if not user or not session_id:
        return jsonify(Success=False, Message='会话不存在'), 400
    session, _device, binding = _session_access(user, int(session_id))
    if not session:
        return jsonify(Success=False, Message='会话不存在或无权限'), 404
    if binding and not binding.can_measure:
        return jsonify(Success=False, Message='无测量权限'), 403
    if session.status != 'paused':
        return jsonify(Success=False, Message='只有暂停中的测量可以继续'), 400
    session.status = 'running'
    session.paused_at = None
    session.update_date_time = datetime.now(timezone.utc)
    live_session = get_live_session(session.device_id)
    if _live_session_matches_db_session(live_session, session):
        upsert_live_session(
            device=_device,
            user_id=session.user_id,
            report_id=session.uid,
            report_name=session.report_name or '',
            status='running',
            packets=[],
            source_type=session.source_type or 'relay',
        )
    db.session.commit()
    return jsonify(Success=True, Message='测量已继续', Data=serialize_session(session))


@monitor_board_bp.route('/measurement/finish', methods=['POST'])
@jwt_required
def measurement_finish():
    user = _current_user()
    data = request.get_json(silent=True) or {}
    session_id = data.get('SessionId') or data.get('session_id')
    if not user or not session_id:
        return jsonify(Success=False, Message='会话不存在'), 400
    session, _device, binding = _session_access(user, int(session_id))
    if not session:
        return jsonify(Success=False, Message='会话不存在或无权限'), 404
    if binding and not binding.can_measure:
        return jsonify(Success=False, Message='无测量权限'), 403
    if session.status not in ('running', 'paused'):
        return jsonify(Success=False, Message='当前测量不能结束'), 400
    now = datetime.now(timezone.utc)
    live_session = get_live_session(session.device_id)
    store = get_session_data_store()
    if not store.has_session(session.id) and _live_session_matches_db_session(live_session, session):
        _apply_live_stats_to_session(session, live_session)
    durable_count = store.record_count(session.id)
    if durable_count > 0:
        _sync_durable_count(session, _device, durable_count)
    if durable_count <= 0:
        session.status = 'discarded'
        session.ended_at = now
        session.is_deleted = True
        session.update_date_time = now
        store.discard(session.id)
        clear_live_session(session.device_id, session.uid)
        db.session.commit()
        return jsonify(
            Success=True,
            Message='当前没有数据，不生产报告',
            Data={'SessionId': session.id, 'Status': 'discarded', 'PacketCount': 0, 'NoData': True},
        )
    session.status = 'ended'
    session.ended_at = now
    session.update_date_time = now
    if _live_session_matches_db_session(live_session, session):
        upsert_live_session(
            device=_device,
            user_id=session.user_id,
            report_id=session.uid,
            report_name=session.report_name or '',
            status='ended',
            packets=[],
            source_type=session.source_type or 'relay',
        )
    db.session.commit()
    return jsonify(Success=True, Message='测量已结束', Data=serialize_session(session))


@monitor_board_bp.route('/measurement/save', methods=['POST'])
@jwt_required
def measurement_save():
    user = _current_user()
    data = request.get_json(silent=True) or {}
    session_id = data.get('SessionId') or data.get('session_id')
    report_name = (data.get('ReportName') or data.get('report_name') or '').strip()
    if not user or not session_id:
        return jsonify(Success=False, Message='会话不存在'), 400
    if not report_name:
        return jsonify(Success=False, Message='请输入报告名称'), 400
    session, _device, binding = _session_access(user, int(session_id))
    if not session:
        return jsonify(Success=False, Message='会话不存在或无权限'), 404
    if binding and not binding.can_measure:
        return jsonify(Success=False, Message='无测量权限'), 403
    if session.status not in ('ended', 'running', 'paused'):
        return jsonify(Success=False, Message='当前测量不能保存'), 400
    now = datetime.now(timezone.utc)
    live_session = get_live_session(session.device_id)
    store = get_session_data_store()
    durable_count = store.record_count(session.id)
    if durable_count > 0:
        _sync_durable_count(session, _device, durable_count)
    if durable_count <= 0:
        session.status = 'discarded'
        session.is_deleted = True
        session.ended_at = now
        session.update_date_time = now
        store.discard(session.id)
        clear_live_session(session.device_id, session.uid)
        db.session.commit()
        return jsonify(Success=False, Message='当前没有数据，不生产报告'), 400
    if session.status in ('running', 'paused'):
        session.ended_at = now
    session.report_name = report_name[:120]
    session.status = 'ended'
    session.report_status = 'COMPLETING'
    session.update_date_time = now
    db.session.commit()
    try:
        report = seal_session_report(session)
    except Exception:
        current_app.logger.exception('Failed to seal measurement report session_id=%s', session.id)
        return jsonify(Success=False, Message='报告封存失败，活动数据已保留'), 503
    clear_live_session(session.device_id, session.uid)
    payload = serialize_report(session)
    payload['Manifest'] = serialize_manifest(report)
    return jsonify(Success=True, Message='报告已保存', Data=payload)


@monitor_board_bp.route('/measurement/discard', methods=['POST'])
@jwt_required
def measurement_discard():
    user = _current_user()
    data = request.get_json(silent=True) or {}
    session_id = data.get('SessionId') or data.get('session_id')
    if not user or not session_id:
        return jsonify(Success=False, Message='会话不存在'), 400
    session, _device, binding = _session_access(user, int(session_id))
    if not session:
        return jsonify(Success=False, Message='会话不存在或无权限'), 404
    if binding and not binding.can_measure:
        return jsonify(Success=False, Message='无测量权限'), 403
    now = datetime.now(timezone.utc)
    session.status = 'discarded'
    session.is_deleted = True
    session.update_date_time = now
    get_session_data_store().discard(session.id)
    clear_live_session(session.device_id, session.uid)
    db.session.commit()
    return jsonify(Success=True, Message='本次测量数据已放弃')


@monitor_board_bp.route('/reports/<int:device_id>', methods=['GET'])
@jwt_required
def reports(device_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    device, _binding = _user_device_access(user, device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403
    page = max(1, request.args.get('page', 1, type=int))
    per_page = min(max(1, request.args.get('per_page', 20, type=int)), 100)
    keyword = (request.args.get('q') or request.args.get('keyword') or '').strip()
    start = request.args.get('start', '').strip()
    end = request.args.get('end', '').strip()

    query = MonitorMeasurementSession.query.filter_by(
        device_id=device_id,
        status='saved',
        is_deleted=False,
    )
    if keyword:
        query = query.filter(MonitorMeasurementSession.report_name.ilike(f'%{keyword}%'))
    if start:
        query = query.filter(MonitorMeasurementSession.saved_at >= start)
    end_dt = _parse_date_end(end)
    if end_dt:
        query = query.filter(MonitorMeasurementSession.saved_at <= end_dt)
    pagination = query.order_by(
        MonitorMeasurementSession.saved_at.desc(),
        MonitorMeasurementSession.id.desc(),
    ).paginate(page=page, per_page=per_page, error_out=False)
    return jsonify(
        Success=True,
        Data=[serialize_report(row) for row in pagination.items],
        Total=pagination.total,
        Page=page,
        PerPage=per_page,
        Pages=pagination.pages,
    )


@monitor_board_bp.route('/report/<int:session_id>', methods=['GET'])
@jwt_required
def report_detail(session_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    session, device, _binding = _session_access(user, session_id)
    if not session or not device or session.status != 'saved':
        return jsonify(Success=False, Message='报告不存在或无权限'), 404

    return jsonify(Success=True, **build_session_detail(session))


@monitor_board_bp.route('/report/<int:session_id>', methods=['PATCH', 'POST'])
@jwt_required
def report_update(session_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    session, device, binding = _session_access(user, session_id)
    if not session or not device or session.status != 'saved':
        return jsonify(Success=False, Message='报告不存在或无权限'), 404
    if binding and not (binding.is_owner or binding.can_measure):
        return jsonify(Success=False, Message='无权编辑该报告'), 403
    data = request.get_json(silent=True) or {}
    report_name = (data.get('ReportName') or data.get('report_name') or '').strip()
    if not report_name:
        return jsonify(Success=False, Message='报告名称不能为空'), 400
    session.report_name = report_name[:120]
    session.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    # 修改时间：2026-07-09  修改原因：报告改名后主动清除 session detail 缓存，确保下次请求返回最新名称。
    clear_session_detail_cache(session.id)
    return jsonify(Success=True, Message='报告已更新', Data=serialize_report(session))


@monitor_board_bp.route('/report/<int:session_id>/delete', methods=['POST', 'DELETE'])
@jwt_required
def report_delete(session_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    session, device, binding = _session_access(user, session_id)
    if not session or not device or session.status != 'saved':
        return jsonify(Success=False, Message='报告不存在或无权限'), 404
    if binding and not (binding.is_owner or binding.can_delete):
        return jsonify(Success=False, Message='无权删除该报告'), 403
    now = datetime.now(timezone.utc)
    session.is_deleted = True
    session.update_date_time = now
    MeasurementReport.query.filter_by(
        session_id=session.id,
        is_deleted=False,
    ).update({'is_deleted': True, 'update_date_time': now}, synchronize_session=False)
    db.session.commit()
    get_session_data_store().discard(session.id)
    # 修改时间：2026-07-09  修改原因：报告删除后主动清除 session detail 和 history items 缓存，
    # 避免客户端读到已删除报告的旧数据。
    clear_session_detail_cache(session.id)
    try:
        from dashboard.live_cache import clear_json_cache
        clear_json_cache(f'ltcontrol:history:items:{session.id}')
    except Exception:
        pass
    return jsonify(Success=True, Message='报告已删除')


@monitor_board_bp.route('/history/<int:device_id>', methods=['GET'])
@jwt_required
def history(device_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    device, _binding = _user_device_access(user, device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403

    page = max(1, request.args.get('page', 1, type=int))
    per_page = min(max(1, request.args.get('per_page', 100, type=int)), 500)
    offset_arg = request.args.get('offset', type=int)
    limit_arg = request.args.get('limit', type=int)
    session_id = request.args.get('SessionId', type=int) or request.args.get('session_id', type=int)
    offset = max(0, offset_arg if offset_arg is not None else (page - 1) * per_page)
    limit = min(max(1, limit_arg or per_page), 500)

    live_session = get_live_session(device_id)
    open_session = get_open_session(device_id)
    if (
        live_session
        and open_session
        and _live_session_matches_db_session(live_session, open_session)
        and (session_id is None or session_id == open_session.id)
    ):
        packets = list(live_session.get('Packets') or [])
        total = len(packets)
        page_packets = list(reversed(packets))[offset:offset + limit]
        items = [{
            'Time': packet.get('Time') or '',
            'TimeIso': packet.get('TimeIso') or '',
            'Value': packet.get('Value'),
            'ShowValue': packet.get('ShowValue'),
            'DeviceCode': packet.get('DeviceCode'),
            'UnitCode': packet.get('UnitCode'),
        } for packet in page_packets]
        return jsonify(
            Success=True,
            Data=items,
            ChartPoints=list(reversed(items)),
            Total=total,
            Pages=(total + limit - 1) // limit if total else 0,
            DeviceName=device.name,
            HardwareId=device.hardware_id or '',
            IsLive=True,
            Storage='sqlite',
        )

    if session_id is not None:
        session = MonitorMeasurementSession.query.filter_by(
            id=session_id,
            device_id=device_id,
            status='saved',
            is_deleted=False,
        ).first()
        if not session:
            return jsonify(Success=False, Message='报告不存在或未保存'), 404
    else:
        session = (
            MonitorMeasurementSession.query.filter_by(
                device_id=device_id,
                status='saved',
                is_deleted=False,
            )
            .order_by(MonitorMeasurementSession.id.desc())
            .first()
        )
        if session is None:
            return jsonify(
                Success=True,
                Data=[],
                ChartPoints=[],
                Total=0,
                Pages=0,
                DeviceName=device.name,
                HardwareId=device.hardware_id or '',
                Storage='sqlite',
            )

    store = get_session_data_store()
    if not store.has_session(session.id):
        return jsonify(Success=False, Message='报告文件不存在'), 404

    _first_seq, last_seq = store.get_stream_range(session.id, device_id)
    total = int(last_seq or 0)
    expected = max(0, total - offset)
    after_seq = max(0, total - offset - limit)
    page_items_asc, _has_more = read_measurement_items(
        session.id,
        device_id,
        after_seq=after_seq,
        limit=limit,
    )
    if expected == 0:
        page_items_asc = []
    elif offset + limit > total and len(page_items_asc) > expected:
        page_items_asc = page_items_asc[-expected:]

    return jsonify(
        Success=True,
        Data=list(reversed(page_items_asc)),
        ChartPoints=page_items_asc,
        Total=total,
        Pages=(total + limit - 1) // limit if total else 0,
        DeviceName=device.name,
        HardwareId=device.hardware_id or '',
        Storage='sqlite',
    )

@monitor_board_bp.route('/activationRecords/<int:device_id>', methods=['GET'])
@jwt_required
def activation_records(device_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    device, _binding = _user_device_access(user, device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403

    page = max(1, request.args.get('page', 1, type=int))
    per_page = min(max(1, request.args.get('per_page', 50, type=int)), 200)
    pagination = paginate_activation_records(device_id, page=page, per_page=per_page)
    return jsonify(
        Success=True,
        Data=[serialize_activation_record(record) for record in pagination.items],
        Total=pagination.total,
        Pages=pagination.pages,
        DeviceName=device.name,
        HardwareId=device.hardware_id or '',
    )


@monitor_board_bp.route('/export/<int:device_id>', methods=['GET'])
@jwt_required
def export(device_id):
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401
    device, binding = _user_device_access(user, device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403
    if binding and not binding.can_download:
        return jsonify(Success=False, Message='No download permission'), 403

    session_id = request.args.get('SessionId', type=int) or request.args.get('session_id', type=int)
    query = MonitorMeasurementSession.query.filter_by(
        device_id=device_id,
        status='saved',
        is_deleted=False,
    )
    if session_id is not None:
        query = query.filter_by(id=session_id)
    session = query.order_by(MonitorMeasurementSession.id.desc()).first()
    if not session:
        return jsonify(Success=False, Message='报告不存在或未保存'), 404

    store = get_session_data_store()
    if not store.has_session(session.id):
        return jsonify(Success=False, Message='报告文件不存在'), 404

    start = _parse_client_datetime(request.args.get('start', '').strip(), None)
    end = _parse_date_end(request.args.get('end', '').strip())
    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(['序号', '设备名称', '硬件ID', '时间', '数值', '原始值', '设备码', '单位码'])
    after_seq = 0
    row_number = 1
    while True:
        items, has_more = read_measurement_items(
            session.id,
            device_id,
            after_seq=after_seq,
            limit=5000,
        )
        if not items:
            break
        for item in items:
            item_time = _parse_client_datetime(item.get('TimeIso'), None)
            if start and item_time and item_time < start:
                continue
            if end and item_time and item_time > end:
                continue
            writer.writerow([
                row_number,
                device.name,
                device.hardware_id or '',
                item.get('Time'),
                item.get('ShowValue'),
                item.get('Value'),
                item.get('DeviceCode'),
                item.get('UnitCode'),
            ])
            row_number += 1
        after_seq = int(items[-1].get('Seq') or after_seq)
        if not has_more:
            break

    return Response(
        output.getvalue().encode('utf-8-sig'),
        mimetype='text/csv',
        headers={'Content-Disposition': f'attachment; filename=monitor_{device.id}.csv'},
    )

@monitor_board_bp.route('/activate', methods=['POST'])
@jwt_required
def activate():
    data = request.get_json(silent=True) or {}
    business_device_id = (data.get('BusinessDeviceId') or data.get('business_device_id') or '').strip()
    card_code = (data.get('CardCode') or data.get('card_code') or '').strip()
    if not business_device_id:
        return jsonify(Success=False, Message='请选择要激活的设备'), 400
    device, err = resolve_device_for_user(g.jwt_user_id, business_device_id)
    if err:
        return jsonify(Success=False, Message=err), 403
    membership = get_device_membership(device.id)
    if is_activation_code_enabled():
        if not card_code:
            return jsonify(Success=False, Message='请输入激活码'), 400
        _card, _membership, _record, consume_err = consume_activation_card_for_device(
            card_code=card_code,
            user_id=g.jwt_user_id,
            device_id=device.id,
        )
        if consume_err:
            return jsonify(Success=False, Message=consume_err), 400
    else:
        if card_code:
            return jsonify(Success=False, Message='当前未启用激活码，不需要输入激活码'), 400
        status = membership_status_payload(membership)
        if status.get('IsActive') and not status.get('CanRequestFreeActivation'):
            return jsonify(Success=True, Message='设备已激活', Data=status)
        allowed, reason = can_apply_free_activation(membership)
        if not allowed:
            return jsonify(Success=False, Message=reason), 400
        extend_device_membership(
            device.id,
            g.jwt_user_id,
            FREE_ACTIVATION_DAYS,
            'free_grant',
            note='Free activation via monitor board API',
        )
    db.session.commit()
    return jsonify(Success=True, Message='设备已激活')


@monitor_board_bp.route('/bindRelay', methods=['POST'])
@jwt_required
def bind_relay():
    data = request.get_json(silent=True) or {}
    hardware_id = (data.get('HardwareId') or data.get('hardware_id') or '').strip()
    device_name = (data.get('Name') or data.get('DeviceName') or data.get('device_name') or '').strip()
    if not hardware_id or not device_name:
        return jsonify(Success=False, Message='硬件ID和设备名称不能为空'), 400
    if len(hardware_id) > 100:
        return jsonify(Success=False, Message='硬件ID长度不能超过100字符'), 400
    device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
    if device:
        existing = DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False).first()
        if existing:
            return jsonify(Success=False, Message='该硬件ID已被绑定'), 400
    else:
        device = Device(
            source_type='relay',
            business_device_id=f"relay-{uuid.uuid4().hex[:16]}",
            hardware_id=hardware_id,
            name=device_name,
            is_manual_created=False,
            is_active=True,
        )
        db.session.add(device)
        db.session.flush()
        db.session.add(DeviceStreamMeta(device_id=device.id, stream_id=f"stream-{uuid.uuid4().hex[:24]}", total_packets=0))
    db.session.add(DeviceBinding(
        user_id=g.jwt_user_id,
        device_id=device.id,
        binding_source='relay',
        is_owner=True,
        can_view=True,
        can_measure=True,
        can_delete=False,
        can_download=True,
    ))
    revoke_stale_auto_bind_grants(device.id)
    db.session.commit()
    return jsonify(Success=True, Message='设备已绑定，请激活该设备后再接收数据')


def _ensure_local_relay_device(user_id: int, hardware_id: str, name: str):
    device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
    if device:
        changed = False
        other_owner = DeviceBinding.query.filter(
            DeviceBinding.device_id == device.id,
            DeviceBinding.user_id != user_id,
            DeviceBinding.is_owner == True,
            DeviceBinding.is_deleted == False,
        ).first()
        if other_owner:
            return None, '该本地配置唯一标识已被其他账号使用'
        binding = DeviceBinding.query.filter_by(
            user_id=user_id,
            device_id=device.id,
            is_deleted=False,
        ).first()
        if not binding:
            db.session.add(DeviceBinding(
                user_id=user_id,
                device_id=device.id,
                binding_source='local',
                is_owner=True,
                can_view=True,
                can_measure=True,
                can_delete=False,
                can_download=True,
            ))
            changed = True
            db.session.flush()
            binding = DeviceBinding.query.filter_by(
                user_id=user_id,
                device_id=device.id,
                is_deleted=False,
            ).first()
        if binding and clear_rebound_activation_if_stale(
            device.id,
            binding.create_date_time,
        ):
            changed = True
        revoke_stale_auto_bind_grants(device.id)
        if name and device.name != name:
            device.name = name
            changed = True
        if not device.is_active:
            device.is_active = True
            changed = True
        if changed:
            device.update_date_time = datetime.now(timezone.utc)
        return device, None

    device = Device(
        source_type='local',
        business_device_id=f"local-{uuid.uuid4().hex[:16]}",
        hardware_id=hardware_id,
        name=name,
        is_manual_created=False,
        is_active=True,
        local_device_id=hardware_id,
    )
    db.session.add(device)
    db.session.flush()
    db.session.add(DeviceStreamMeta(
        device_id=device.id,
        stream_id=f"stream-{uuid.uuid4().hex[:24]}",
        total_packets=0,
    ))
    db.session.add(DeviceBinding(
        user_id=user_id,
        device_id=device.id,
        binding_source='local',
        is_owner=True,
        can_view=True,
        can_measure=True,
        can_delete=False,
        can_download=True,
    ))
    revoke_stale_auto_bind_grants(device.id)
    return device, None


def _device_binding_user_ids(device_id: int) -> list[int]:
    return [
        b.user_id
        for b in DeviceBinding.query.filter_by(
            device_id=device_id,
            is_deleted=False,
        ).all()
    ]


def _notify_device_bindings(device_id: int, extra_user_ids=None) -> None:
    affected_user_ids = set(_device_binding_user_ids(device_id))
    affected_user_ids.update(int(uid) for uid in (extra_user_ids or []) if uid is not None)
    notify_dashboard_users(affected_user_ids)


def _delete_unsaved_local_session(device_id: int, user_id: int, report_id: str, now) -> None:
    if not report_id:
        return
    sessions = MonitorMeasurementSession.query.filter(
        MonitorMeasurementSession.uid == report_id[:64],
        MonitorMeasurementSession.device_id == device_id,
        MonitorMeasurementSession.user_id == user_id,
        MonitorMeasurementSession.source_type == 'local',
        MonitorMeasurementSession.status != 'saved',
        MonitorMeasurementSession.is_deleted == False,
    ).all()
    for session in sessions:
        get_session_data_store().discard(session.id)
        session.is_deleted = True
        session.status = 'discarded'
        session.update_date_time = now


def _parse_local_live_packets(packets, now):
    accepted = 0
    rejected = 0
    live_packets = []
    for item in packets:
        packet_time = now
        if isinstance(item, dict):
            payload_hex = (item.get('PayloadHex') or item.get('payload_hex') or '').strip()
            packet_time = _parse_client_datetime(
                item.get('MeasuredAt') or item.get('measured_at') or item.get('TimeIso'),
                now,
            )
        else:
            payload_hex = str(item).strip()
        if not payload_hex:
            rejected += 1
            continue
        parsed = parse_payload_hex(payload_hex)
        if not parsed.parse_ok:
            rejected += 1
            continue
        measurement, _err = parse_measurement(payload_hex)
        if measurement is not None:
            live_packets.append({
                'Time': packet_time.strftime('%Y-%m-%d %H:%M:%S') if packet_time else '',
                'TimeIso': packet_time.isoformat() if packet_time else None,
                'Value': measurement.value,
                'ShowValue': measurement.show_value,
                'DeviceCode': measurement.device_code,
                'UnitCode': measurement.unit_code,
                'DecimalPlaces': measurement.decimal_places,
                'PayloadHex': payload_hex,
                'RawPacketHex': measurement.raw_hex,
            })
        accepted += 1
    return accepted, rejected, live_packets


@monitor_board_bp.route('/upsertLocalRelay', methods=['POST'])
@jwt_required
def upsert_local_relay():
    data = request.get_json(silent=True) or {}
    hardware_id = (data.get('HardwareId') or data.get('hardware_id') or '').strip()
    name = (data.get('Name') or data.get('DeviceName') or data.get('device_name') or '').strip()
    if not hardware_id or not name:
        return jsonify(Success=False, Message='配置唯一标识和名称不能为空'), 400
    if len(hardware_id) > 100:
        return jsonify(Success=False, Message='配置唯一标识长度不能超过100字符'), 400
    try:
        device, err = _ensure_local_relay_device(g.jwt_user_id, hardware_id, name)
        if err:
            return jsonify(Success=False, Message=err), 400
        db.session.commit()
        return jsonify(Success=True, Message='本地连接配置已同步，请激活该设备后再接收数据', Data={
            'DeviceId': device.id,
            'BusinessDeviceId': device.business_device_id,
            'HardwareId': device.hardware_id,
            'Name': device.name,
            'Activation': membership_status_payload(get_device_membership(device.id)),
        })
    except Exception as exc:
        db.session.rollback()
        current_app.logger.exception(
            'upsertLocalRelay failed user_id=%s remote=%s hardware_id=%s name=%s error=%s',
            getattr(g, 'jwt_user_id', None),
            request.remote_addr,
            hardware_id,
            name,
            exc,
        )
        return jsonify(Success=False, Message=f'本地连接配置同步失败: {exc}'), 500


@monitor_board_bp.route('/uploadLocalRelayData', methods=['POST'])
@jwt_required
def upload_local_relay_data():
    """接收手机端/电脑端本地采集报告批次。

    修改时间：2026-07-14  修改原因：增加从客户端 SQLite 到服务端三层存储的阅读导航。
    1. 客户端从本地 MonitorBoardLocalRelayPacket 表读取 PayloadHex/MeasuredAt 并上传；
    2. 本接口重新解析和校验原始帧，不能直接信任客户端计算值；
    3. 原始测量点先按 batch_id 幂等提交到会话专属 SQLite；
    4. 提交成功后更新 MySQL 中设备流、会话状态、记录数和时间范围等基础元数据；
    5. running/paused/ended 再更新 Redis 实时看板缓存；saved 封存 SQLite 报告文件，
       将文件版本、路径、大小、SHA256 等索引写入 MySQL，最后清理实时缓存。
    discarded 会删除未封存的会话 SQLite 和对应缓存，并软删除 MySQL 会话元数据。
    """
    data = request.get_json(silent=True) or {}
    hardware_id = (data.get('HardwareId') or data.get('hardware_id') or '').strip()
    name = (data.get('Name') or data.get('DeviceName') or data.get('device_name') or hardware_id).strip()
    report_id = (data.get('ReportId') or data.get('report_id') or '').strip()
    report_name = (data.get('ReportName') or data.get('report_name') or '').strip()
    requested_status = (data.get('Status') or data.get('status') or 'saved').strip().lower()
    if requested_status not in ('running', 'paused', 'ended', 'saved', 'discarded'):
        requested_status = 'saved'
    packets = data.get('Packets') or data.get('packets') or []
    if not hardware_id:
        return jsonify(Success=False, Message='配置唯一标识不能为空'), 400
    if not isinstance(packets, list):
        return jsonify(Success=False, Message='Packets must be a list'), 400
    if not report_name and requested_status == 'saved':
        return jsonify(
            Success=True,
            Message='未提供报告名称，本次本地监听数据未保存',
            Data={'Accepted': 0, 'Rejected': len(packets), 'Discarded': len(packets)},
        )

    device, err = _ensure_local_relay_device(g.jwt_user_id, hardware_id, name)
    if err:
        return jsonify(Success=False, Message=err), 400
    current_user = db.session.get(User, g.jwt_user_id)
    if not (current_user and current_user.is_admin):
        membership = get_device_membership(device.id)
        if not membership or not membership.is_active:
            ever_activated = membership and membership.ever_activated
            return jsonify(
                Success=False,
                Message='请先激活该设备后再同步本地连接数据',
                Code='DEVICE_MEMBERSHIP_EXPIRED' if ever_activated else 'DEVICE_MEMBERSHIP_REQUIRED',
            ), 403

    stream_meta = DeviceStreamMeta.query.filter_by(device_id=device.id, is_deleted=False).first()
    if not stream_meta:
        stream_meta = DeviceStreamMeta(
            device_id=device.id,
            stream_id=f"stream-{uuid.uuid4().hex[:24]}",
            total_packets=0,
        )
        db.session.add(stream_meta)

    now = datetime.now(timezone.utc).replace(tzinfo=None)
    session = None
    if report_id:
        session = MonitorMeasurementSession.query.filter_by(
            uid=report_id[:64],
            device_id=device.id,
            user_id=g.jwt_user_id,
            source_type='local',
            is_deleted=False,
        ).order_by(MonitorMeasurementSession.id.desc()).first()

    if requested_status == 'discarded':
        clear_live_session(device.id, report_id[:64] if report_id else None)
        if session:
            discarded_count = int(session.record_count or 0)
            get_session_data_store().discard(session.id)
            session.is_deleted = True
            session.status = 'discarded'
            session.report_status = 'DISCARDED'
            session.update_date_time = now
            stream_meta.total_packets = max(0, int(stream_meta.total_packets or 0) - discarded_count)
            if stream_meta.total_packets == 0:
                stream_meta.first_data_time = None
                stream_meta.last_data_time = None
            stream_meta.update_date_time = now
        _delete_unsaved_local_session(device.id, g.jwt_user_id, report_id, now)
        db.session.commit()
        _notify_device_bindings(device.id)
        return jsonify(Success=True, Message='本次采集已放弃', Data={'Accepted': 0, 'Rejected': 0})

    if not session:
        session_kwargs = {'uid': report_id[:64]} if report_id else {}
        session = MonitorMeasurementSession(
            **session_kwargs,
            device_id=device.id,
            user_id=g.jwt_user_id,
            source_type='local',
            report_name=report_name[:120],
            status='running',
            report_status='ACTIVE',
            started_at=now,
        )
        db.session.add(session)
        db.session.flush()

    # 客户端上传的是原始十六进制帧；服务端在这里再次执行长度、帧头、校验和及
    # 数值解析，live_packets 才是后续 SQLite/Redis 共用的规范化数据结构。
    parsed_count, rejected, live_packets = _parse_local_live_packets(packets, now)
    session_management_cache.record_outcome(
        session.id,
        received=len(packets),
        rejected=rejected,
    )
    durable_packets = [{
        'measured_at': _parse_client_datetime(item.get('TimeIso'), now),
        'value': item.get('Value'),
        'show_value': item.get('ShowValue'),
        'device_code': item.get('DeviceCode'),
        'unit_code': item.get('UnitCode'),
        'decimal_places': item.get('DecimalPlaces') or 0,
        'payload_hex': item.get('PayloadHex'),
        'raw_packet_hex': item.get('RawPacketHex'),
    } for item in live_packets]
    accepted = 0
    if durable_packets:
        batch_id = str(data.get('BatchId') or data.get('batch_id') or '').strip()
        if not batch_id:
            batch_id = deterministic_batch_id(
                f'local-{hardware_id}-{session.uid}',
                live_packets,
            )
        try:
            # SQLite 是原始测量点的正式落点。若提交失败，保留客户端 pending 状态并
            # 返回 503，不能先提交 MySQL 计数或 Redis 实时值。
            result = append_measurement_packets(
                session=session,
                device=device,
                packets=durable_packets,
                batch_id=batch_id,
                producer_device_id=hardware_id,
                source_type='local',
            )
        except Exception:
            db.session.rollback()
            session_management_cache.record_outcome(
                session.id,
                failed=len(durable_packets),
            )
            current_app.logger.exception('Local SQLite commit failed session_id=%s', session.id)
            return jsonify(
                Success=False,
                Message='本地数据持久化失败，请保留本地数据并重试',
                Code='SQLITE_COMMIT_FAILED',
            ), 503
        accepted = int(result.get('accepted_count') or 0)
        # 修改时间：2026-07-14  修改原因：明确“基础数据入 MySQL”的具体含义。
        # 这里更新的是会话计数、起止时间和设备流统计等低频基础元数据；原始高频
        # measurement_records 已在 SQLite，不再逐点复制到 MySQL。
        if not result.get('duplicate') and accepted:
            previous_count = int(session.record_count or 0)
            session.record_count = previous_count + accepted
            first_time = min(item['measured_at'] for item in durable_packets)
            last_time = max(item['measured_at'] for item in durable_packets)
            session.started_at = min(session.started_at or first_time, first_time)
            session.last_data_time = last_time
            if not stream_meta.first_data_time:
                stream_meta.first_data_time = first_time
            stream_meta.last_data_time = last_time
            stream_meta.total_packets = (stream_meta.total_packets or 0) + accepted
            stream_meta.update_date_time = now

    session.report_name = report_name[:120] or session.report_name
    session.update_date_time = now
    if requested_status == 'running':
        session.status = 'running'
        session.paused_at = None
    elif requested_status == 'paused':
        session.status = 'paused'
        session.paused_at = now
    elif requested_status in ('ended', 'saved'):
        session.status = 'ended'
        session.ended_at = now
        session.paused_at = None

    # SQLite 已提交后再写短期 Redis/内存热缓存。Redis 用于实时显示，过期或故障时
    # 正式记录仍在 SQLite；随后 db.session.commit() 固化 MySQL 会话状态和基础计数。
    if requested_status in ('running', 'paused', 'ended'):
        upsert_live_session(
            device=device,
            user_id=g.jwt_user_id,
            report_id=session.uid,
            report_name=session.report_name or '',
            status=requested_status,
            packets=live_packets,
            source_type='local',
        )
        db.session.commit()
        _notify_device_bindings(device.id)
        return jsonify(
            Success=True,
            Message=f'已持久化 {accepted} 条实时数据',
            Data={'Accepted': accepted, 'Rejected': rejected, 'SessionId': session.id},
        )

    if int(session.record_count or 0) <= 0 or not get_session_data_store().has_session(session.id):
        db.session.rollback()
        return jsonify(Success=False, Message='当前没有数据，不生产报告'), 400
    session.report_status = 'COMPLETING'
    db.session.commit()
    try:
        # saved 表示用户确认生成报告：封存活动 SQLite、生成版本和文件校验信息，
        # seal_session_report 再把报告索引写入 MySQL。封存成功后才清 Redis 实时快照。
        report = seal_session_report(session)
    except Exception:
        current_app.logger.exception('Local report seal failed session_id=%s', session.id)
        return jsonify(Success=False, Message='报告封存失败，活动数据已保留'), 503
    clear_live_session(device.id, session.uid)
    _notify_device_bindings(device.id)
    return jsonify(
        Success=True,
        Message=f'已同步 {accepted} 条数据并封存报告',
        Data={
            'Accepted': accepted,
            'Rejected': rejected,
            'SessionId': session.id,
            'Manifest': serialize_manifest(report),
        },
    )


@monitor_board_bp.route('/unbind/<int:binding_id>', methods=['POST'])
@jwt_required
def unbind(binding_id):
    user = _current_user()
    binding = DeviceBinding.query.filter_by(id=binding_id, is_deleted=False).first()
    if not user or not binding:
        return jsonify(Success=False, Message='绑定记录不存在'), 404
    if not user.is_admin and binding.user_id != user.id:
        return jsonify(Success=False, Message='权限不足'), 403
    unbind_monitor_device_binding(binding, actor_is_admin=bool(user.is_admin))
    db.session.commit()
    return jsonify(Success=True, Message='设备已解绑，设备状态已重置')


@monitor_board_bp.route('/deleteLocalRelayConfig', methods=['POST'])
@jwt_required
def delete_local_relay_config():
    user = _current_user()
    if not user:
        return jsonify(Success=False, Message='User not found'), 401

    data = request.get_json(silent=True) or {}
    device, binding = _resolve_local_binding_from_request(user, data)
    if not device:
        return jsonify(Success=True, Message='服务器本地连接配置不存在，已按本地删除处理')
    if not binding:
        active_binding = DeviceBinding.query.filter_by(
            device_id=device.id,
            is_deleted=False,
        ).first()
        if active_binding:
            return jsonify(Success=False, Message='配置不存在或无权限'), 403
        return jsonify(Success=True, Message='服务器本地连接配置已删除')

    unbind_monitor_device_binding(binding, actor_is_admin=bool(user.is_admin))
    db.session.commit()
    return jsonify(Success=True, Message='本地连接配置及服务器数据已删除')


@monitor_board_bp.route('/share', methods=['POST'])
@jwt_required
def share():
    data = request.get_json(silent=True) or {}
    device_ids = data.get('DeviceIds') or data.get('device_ids') or []
    to_login = (data.get('ToLogin') or data.get('to_login') or '').strip()
    if not device_ids or not to_login:
        return jsonify(Success=False, Message='请选择设备并填写目标账户'), 400
    target = User.query.filter_by(login_name=to_login, is_deleted=False).first()
    if not target:
        return jsonify(Success=False, Message=f'账户 [{to_login}] 不存在'), 404
    if target.id == g.jwt_user_id:
        return jsonify(Success=False, Message='不能将设备分享给自己'), 400
    user = _current_user()
    created = 0
    for raw_id in device_ids:
        try:
            device_id = int(raw_id)
        except (TypeError, ValueError):
            continue
        owner = DeviceBinding.query.filter_by(device_id=device_id, user_id=g.jwt_user_id, is_owner=True, is_deleted=False).first()
        if not owner and not (user and user.is_admin):
            continue
        already = DeviceBinding.query.filter_by(device_id=device_id, user_id=target.id, is_deleted=False).first()
        pending = DeviceShareInvitation.query.filter_by(device_id=device_id, to_user_id=target.id, status='pending', is_deleted=False).first()
        if already or pending:
            continue
        db.session.add(DeviceShareInvitation(device_id=device_id, from_user_id=g.jwt_user_id, to_user_id=target.id, status='pending'))
        created += 1
    db.session.commit()
    if created == 0:
        return jsonify(Success=False, Message='没有可发送的新共享邀请'), 400
    return jsonify(Success=True, Message=f'已发送 {created} 个共享邀请')


@monitor_board_bp.route('/invitations', methods=['GET'])
@jwt_required
def invitations():
    rows = (
        db.session.query(DeviceShareInvitation, Device, User)
        .join(Device, DeviceShareInvitation.device_id == Device.id)
        .join(User, DeviceShareInvitation.from_user_id == User.id)
        .filter(DeviceShareInvitation.to_user_id == g.jwt_user_id)
        .filter(DeviceShareInvitation.is_deleted == False)
        .filter(DeviceShareInvitation.status.in_(['pending', 'accepted', 'rejected']))
        .order_by(DeviceShareInvitation.create_date_time.desc())
        .all()
    )
    data = [{
        'InviteId': inv.id,
        'Status': inv.status,
        'DeviceId': dev.id,
        'DeviceName': dev.name,
        'HardwareId': dev.hardware_id or '',
        'FromLoginName': from_user.login_name,
        'FromRealName': from_user.real_name or from_user.login_name,
        'Time': inv.create_date_time.strftime('%Y-%m-%d %H:%M') if inv.create_date_time else '',
    } for inv, dev, from_user in rows]
    return jsonify(Success=True, Data=data)


@monitor_board_bp.route('/invitations/<int:invite_id>/<action>', methods=['POST'])
@jwt_required
def invitation_action(invite_id, action):
    if action not in ('accept', 'reject'):
        return jsonify(Success=False, Message='不支持的操作'), 400
    invite = DeviceShareInvitation.query.filter_by(id=invite_id, to_user_id=g.jwt_user_id, status='pending', is_deleted=False).first()
    if not invite:
        return jsonify(Success=False, Message='邀请不存在或已处理'), 404
    if action == 'accept':
        already = DeviceBinding.query.filter_by(device_id=invite.device_id, user_id=g.jwt_user_id, is_deleted=False).first()
        if not already:
            db.session.add(DeviceBinding(
                user_id=g.jwt_user_id,
                device_id=invite.device_id,
                binding_source='share',
                is_owner=False,
                can_view=True,
                can_measure=False,
                can_delete=False,
                can_download=True,
            ))
        invite.status = 'accepted'
        msg = '已接受分享，设备已添加到您的列表'
    else:
        invite.status = 'rejected'
        msg = '已拒绝分享邀请'
    invite.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(Success=True, Message=msg)
