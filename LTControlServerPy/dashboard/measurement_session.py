from datetime import datetime, timezone
from typing import Optional

from models.measurement import MonitorMeasurementSession
from storage.measurement_records import measurement_stats, read_measurement_items
from storage.sqlite_session_store import get_session_data_store


OPEN_STATUSES = ('running', 'paused', 'ended')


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
    return (
        format_measurement_value(min_value, decimal_places),
        format_measurement_value(max_value, decimal_places),
        format_measurement_value(avg_value, decimal_places),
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
    return (
        MonitorMeasurementSession.query.filter_by(
            device_id=device_id,
            status='running',
            is_deleted=False,
        )
        .order_by(MonitorMeasurementSession.id.desc())
        .first()
    )


def _session_stats(session: MonitorMeasurementSession) -> dict:
    # 高频会话元数据接口不得扫描原始 SQLite 记录；完整统计只在详情读取时计算。
    return {
        'count': int(session.record_count or 0),
        'min': None,
        'max': None,
        'avg': None,
        'decimal_places': 0,
        'has_more': False,
    }


def serialize_session(session: Optional[MonitorMeasurementSession]):
    if session is None:
        return None
    stats = _session_stats(session)
    count = int(session.record_count or stats['count'] or 0)
    min_value, max_value, avg_value = format_stat_values(
        count,
        stats['min'],
        stats['max'],
        stats['avg'],
        stats['decimal_places'],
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
        'UpdatedAt': (
            session.update_date_time.isoformat()
            if session.update_date_time else None
        ),
        'PacketCount': count,
        'MinValue': min_value,
        'MaxValue': max_value,
        'AvgValue': avg_value,
        'DecimalPlaces': int(stats['decimal_places'] or 0),
        'ReportStatus': session.report_status or 'ACTIVE',
        'ReportVersion': int(session.current_report_version or 0),
        'RecordCount': count,
    }


def serialize_report(session: MonitorMeasurementSession):
    device = session.device
    return {
        **serialize_session(session),
        'DeviceName': device.name if device else '',
        'HardwareId': (device.hardware_id or '') if device else '',
    }


def apply_measurement_to_session(session: MonitorMeasurementSession, value: float):
    session.record_count = int(session.record_count or 0) + 1
    session.last_data_time = datetime.now(timezone.utc)
    session.update_date_time = session.last_data_time


def recalculate_session_stats(session: MonitorMeasurementSession):
    stats = _session_stats(session)
    session.record_count = int(stats['count'] or 0)
    session.update_date_time = datetime.now(timezone.utc)
    return session


def _session_detail_cache_key(session_id: int) -> str:
    return f'ltcontrol:session:detail:{int(session_id)}'


def clear_session_detail_cache(session_id: int) -> None:
    try:
        from dashboard.live_cache import clear_json_cache
        clear_json_cache(_session_detail_cache_key(session_id))
    except Exception:
        pass


def build_session_detail(session: MonitorMeasurementSession):
    if not get_session_data_store().has_session(session.id):
        report = serialize_report(session)
        return {
            'Report': report,
            'Data': [],
            'ChartPoints': [],
            'Total': 0,
            'HasMore': False,
            'DeviceName': session.device.name if session.device else '',
            'HardwareId': (session.device.hardware_id or '') if session.device else '',
        }

    items, has_more = read_measurement_items(session.id, session.device_id, limit=5000)
    stats = measurement_stats(session.id, session.device_id)
    decimal_places = int(stats['decimal_places'] or 0)
    report = serialize_report(session)
    report.update({
        'PacketCount': int(stats['count'] or 0),
        'MinValue': format_measurement_value(stats['min'], decimal_places),
        'MaxValue': format_measurement_value(stats['max'], decimal_places),
        'AvgValue': format_measurement_value(stats['avg'], decimal_places),
        'DecimalPlaces': decimal_places,
        'HasMore': has_more,
        'Storage': 'sqlite',
    })
    return {
        'Report': report,
        'Data': list(reversed(items)),
        'ChartPoints': items,
        'Total': int(stats['count'] or 0),
        'HasMore': has_more,
        'DeviceName': session.device.name if session.device else '',
        'HardwareId': (session.device.hardware_id or '') if session.device else '',
    }
