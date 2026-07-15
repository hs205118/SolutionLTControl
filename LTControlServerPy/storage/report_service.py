from __future__ import annotations

from datetime import datetime, timezone

from extensions import db
from models.measurement import MeasurementReport, MonitorMeasurementSession

from .sqlite_session_store import get_session_data_store


def utc_naive_now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def to_epoch_ms(value: datetime | None) -> int | None:
    if value is None:
        return None
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return int(value.timestamp() * 1000)


def seal_session_report(session: MonitorMeasurementSession,
                        app_min_version: str = '1.1.0') -> MeasurementReport:
    """把活动会话 SQLite 封存成不可变报告，并在 MySQL 登记基础索引。

    修改时间：2026-07-14  修改原因：说明完整流程最后的 SQLite -> MySQL 衔接。
    seal_report 会停止写入、合并 WAL、校验 SQLite、复制为版本文件并计算 SHA256；随后
    MeasurementReport 只把版本、路径、大小、校验值、记录数和时间范围写入 MySQL。
    原始测量行仍只存在报告 SQLite 中，避免在 MySQL 重复存储高频大数据。
    """
    ready = MeasurementReport.query.filter_by(
        session_id=session.id,
        report_version=int(session.current_report_version or 0),
        status='READY',
        is_deleted=False,
    ).first()
    if ready and session.status == 'saved' and session.report_status == 'READY':
        return ready

    version = int(session.current_report_version or 0) + 1
    completed_at = utc_naive_now()
    session.report_status = 'CREATING'
    db.session.commit()
    try:
        sealed = get_session_data_store().seal_report(
            session.id,
            version,
            to_epoch_ms(completed_at),
            {
                'test_name': session.report_name or '',
                'end_time_ms': to_epoch_ms(session.ended_at or completed_at),
            },
        )
        etag = f'"session-{session.id}-v{version}-{sealed["file_sha256"][:16]}"'
        # 这是“基础数据入 MySQL”的报告索引部分：它让列表、权限和下载接口无需扫描
        # SQLite 文件即可定位报告，但不包含每一个 measurement_records 原始点。
        report = MeasurementReport(
            session_id=session.id,
            report_version=version,
            report_schema_version=sealed['schema_version'],
            app_min_version=app_min_version,
            status='READY',
            file_path=sealed['file_path'],
            file_size=sealed['file_size'],
            file_sha256=sealed['file_sha256'],
            etag=etag,
            record_count=sealed['record_count'],
            stream_count=sealed['stream_count'],
            start_time_ms=to_epoch_ms(session.started_at),
            end_time_ms=to_epoch_ms(session.ended_at or completed_at),
            completed_at=completed_at,
        )
        db.session.add(report)
        session.current_report_version = version
        session.report_status = 'READY'
        session.record_count = sealed['record_count']
        session.status = 'saved'
        session.saved_at = completed_at
        if not session.ended_at:
            session.ended_at = completed_at
        session.update_date_time = completed_at
        db.session.commit()
        return report
    except Exception:
        db.session.rollback()
        current = db.session.get(MonitorMeasurementSession, session.id)
        if current is not None:
            current.report_status = 'SEAL_FAILED'
            current.update_date_time = utc_naive_now()
            db.session.commit()
        raise


def serialize_manifest(report: MeasurementReport) -> dict:
    completed = report.completed_at
    return {
        'session_id': report.session_id,
        'report_status': report.status,
        'report_version': report.report_version,
        'schema_version': report.report_schema_version,
        'app_min_version': report.app_min_version,
        'file_name': f'session_{report.session_id}_v{report.report_version}.sqlite',
        'file_size': int(report.file_size or 0),
        'sha256': report.file_sha256,
        'etag': report.etag,
        'download_url': (
            f'/api/v2/reports/{report.session_id}/versions/'
            f'{report.report_version}/download'
        ),
        'record_count': int(report.record_count or 0),
        'stream_count': int(report.stream_count or 0),
        'completed_at': completed.replace(tzinfo=timezone.utc).isoformat() if completed else None,
    }
