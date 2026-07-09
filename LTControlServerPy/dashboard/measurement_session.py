from datetime import datetime, timezone
from typing import Optional

from extensions import db
from gateway_ingest.parser import parse_measurement
from models.device import RelayIngressRecord
from models.measurement import MeasurementData, MonitorMeasurementSession


OPEN_STATUSES = ('running', 'paused', 'ended')


def _decimal_places_for_session(session_id: int) -> int:
    value = (
        db.session.query(db.func.max(MeasurementData.decimal_places))
        .filter(
            MeasurementData.session_id == session_id,
            MeasurementData.is_deleted == False,
        )
        .scalar()
    )
    return int(value or 0)


def format_measurement_value(value, decimal_places: int):
    if value is None:
        return None
    places = max(0, int(decimal_places or 0))
    if places == 0:
        return str(int(round(float(value))))
    return f'{float(value):.{places}f}'


def format_stat_values(count: int, min_value, max_value, avg_value, decimal_places: int):
    if not count:
        return None, None, None
    places = max(0, int(decimal_places or 0))
    return (
        format_measurement_value(min_value, places),
        format_measurement_value(max_value, places),
        format_measurement_value(avg_value, places),
    )


def get_open_session(device_id: int):
    return (
        MonitorMeasurementSession.query.filter(
            MonitorMeasurementSession.device_id == device_id,
            MonitorMeasurementSession.status.in_(OPEN_STATUSES),
            MonitorMeasurementSession.is_deleted == False,
        )
        .order_by(MonitorMeasurementSession.id.desc())
        .first()
    )


def get_running_session(device_id: int):
    return MonitorMeasurementSession.query.filter_by(
        device_id=device_id,
        status='running',
        is_deleted=False,
    ).order_by(MonitorMeasurementSession.id.desc()).first()


def serialize_session(session: Optional[MonitorMeasurementSession]):
    if session is None:
        return None
    decimal_places = _decimal_places_for_session(session.id)
    min_value, max_value, avg_value = format_stat_values(
        int(session.packet_count or 0),
        session.min_value,
        session.max_value,
        session.avg_value,
        decimal_places,
    )
    return {
        'SessionId': session.id,
        'SessionUid': session.uid,
        'DeviceId': session.device_id,
        'UserId': session.user_id,
        'SourceType': session.source_type,
        'ReportName': session.report_name or '',
        'Status': session.status,
        'StartedAt': session.started_at.isoformat() if session.started_at else None,
        'PausedAt': session.paused_at.isoformat() if session.paused_at else None,
        'EndedAt': session.ended_at.isoformat() if session.ended_at else None,
        'SavedAt': session.saved_at.isoformat() if session.saved_at else None,
        'PacketCount': session.packet_count or 0,
        'MinValue': min_value,
        'MaxValue': max_value,
        'AvgValue': avg_value,
        'DecimalPlaces': decimal_places,
    }


def serialize_report(session: MonitorMeasurementSession):
    device = session.device
    return {
        **serialize_session(session),
        'DeviceName': device.name if device else '',
        'HardwareId': (device.hardware_id or '') if device else '',
    }


def apply_measurement_to_session(session: MonitorMeasurementSession, value: float):
    count = int(session.packet_count or 0)
    current_avg = float(session.avg_value or 0)
    next_count = count + 1
    session.packet_count = next_count
    session.min_value = value if session.min_value is None else min(session.min_value, value)
    session.max_value = value if session.max_value is None else max(session.max_value, value)
    session.avg_value = ((current_avg * count) + value) / next_count
    session.update_date_time = datetime.now(timezone.utc)


def recalculate_session_stats(session: MonitorMeasurementSession):
    rows = (
        db.session.query(
            db.func.count(MeasurementData.id),
            db.func.min(MeasurementData.value),
            db.func.max(MeasurementData.value),
            db.func.avg(MeasurementData.value),
        )
        .filter(
            MeasurementData.session_id == session.id,
            MeasurementData.is_deleted == False,
        )
        .first()
    )
    count, min_value, max_value, avg_value = rows or (0, None, None, None)
    session.packet_count = int(count or 0)
    session.min_value = min_value
    session.max_value = max_value
    session.avg_value = avg_value
    session.update_date_time = datetime.now(timezone.utc)
    return session


# 修改时间：2026-07-09  修改原因：build_session_detail 每次都查询所有 RelayIngressRecord 并逐条
# 调用 parse_measurement 解析，对于包含大量数据包的已保存报告（status='saved'）耗时明显。
# 已保存报告数据不可变，故对其结果用 Redis 缓存 600s，避免重复 DB 查询和 CPU 解析。
# 报告删除/更新时通过 clear_session_detail_cache 主动失效。


def _session_detail_cache_key(session_id: int) -> str:
    return f'ltcontrol:session:detail:{int(session_id)}'


def clear_session_detail_cache(session_id: int) -> None:
    """报告删除/更新时调用，主动清除已缓存的报告详情。"""
    try:
        from dashboard.live_cache import clear_json_cache
        clear_json_cache(_session_detail_cache_key(session_id))
    except Exception:
        pass


def build_session_detail(session: MonitorMeasurementSession):
    # 仅对已保存报告（status='saved'）使用缓存，进行中的 session 不缓存
    is_saved = getattr(session, 'status', None) == 'saved'
    if is_saved:
        try:
            from dashboard.live_cache import get_redis_only_cache
            cached = get_redis_only_cache(_session_detail_cache_key(session.id))
            if cached is not None:
                return cached
        except Exception:
            pass
    recalculate_session_stats(session)
    records = RelayIngressRecord.query.filter_by(
        session_id=session.id,
        is_deleted=False,
        parse_ok=True,
    ).order_by(RelayIngressRecord.recv_time.asc(), RelayIngressRecord.id.asc()).all()
    items = []
    for rec in records:
        m, _err = parse_measurement(rec.payload_hex)
        if not m:
            continue
        items.append({
            'Time': rec.recv_time.strftime('%Y-%m-%d %H:%M:%S') if rec.recv_time else '',
            'TimeIso': rec.recv_time.isoformat() if rec.recv_time else '',
            'Value': m.value,
            'ShowValue': m.show_value,
            'DeviceCode': m.device_code,
            'UnitCode': m.unit_code,
        })
    result = {
        'Report': serialize_report(session),
        'Data': list(reversed(items)),
        'ChartPoints': items,
        'Total': len(items),
        'DeviceName': session.device.name if session.device else '',
        'HardwareId': (session.device.hardware_id or '') if session.device else '',
    }
    if is_saved:
        try:
            from dashboard.live_cache import set_redis_only_cache
            set_redis_only_cache(_session_detail_cache_key(session.id), result, 600)
        except Exception:
            pass
    return result
