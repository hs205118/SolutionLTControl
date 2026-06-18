from datetime import datetime, timezone
from typing import Optional

from extensions import db
from gateway_ingest.parser import parse_measurement
from models.device import RelayIngressRecord
from models.measurement import MeasurementData, MonitorMeasurementSession


OPEN_STATUSES = ('running', 'paused', 'ended')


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
        'MinValue': session.min_value,
        'MaxValue': session.max_value,
        'AvgValue': session.avg_value,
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


def build_session_detail(session: MonitorMeasurementSession):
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
    return {
        'Report': serialize_report(session),
        'Data': list(reversed(items)),
        'ChartPoints': items,
        'Total': len(items),
        'DeviceName': session.device.name if session.device else '',
        'HardwareId': (session.device.hardware_id or '') if session.device else '',
    }
