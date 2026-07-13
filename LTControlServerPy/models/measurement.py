from datetime import datetime, timezone
from extensions import db
from models.base import BaseModel


class MonitorMeasurementSession(BaseModel):
    __tablename__ = 'monitor_measurement_sessions'
    __table_args__ = (
        db.Index(
            'ix_monitor_measurement_sessions_device_deleted_status_id',
            'device_id',
            'is_deleted',
            'status',
            'id',
        ),
    )

    device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=False, index=True)
    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    source_type = db.Column(db.String(20), nullable=False, default='relay', index=True)
    report_name = db.Column(db.String(120), nullable=True)
    # running / paused / ended / saved / discarded
    status = db.Column(db.String(20), nullable=False, default='running', index=True)
    started_at = db.Column(db.DateTime, nullable=False, default=lambda: datetime.now(timezone.utc), index=True)
    paused_at = db.Column(db.DateTime, nullable=True)
    ended_at = db.Column(db.DateTime, nullable=True)
    saved_at = db.Column(db.DateTime, nullable=True)
    # 原始数据和统计值保存在会话 SQLite；MySQL 仅保存会话和报告元数据。
    current_report_version = db.Column(db.Integer, nullable=False, default=0)
    report_status = db.Column(db.String(32), nullable=False, default='ACTIVE', index=True)
    last_data_time = db.Column(db.DateTime, nullable=True)
    record_count = db.Column(db.BigInteger, nullable=False, default=0)

    device = db.relationship('Device', foreign_keys=[device_id])


class MeasurementReport(BaseModel):
    __tablename__ = 'measurement_reports'
    __table_args__ = (
        db.UniqueConstraint('session_id', 'report_version', name='uq_measurement_report_session_version'),
    )

    session_id = db.Column(
        db.Integer,
        db.ForeignKey('monitor_measurement_sessions.id'),
        nullable=False,
        index=True,
    )
    report_version = db.Column(db.Integer, nullable=False)
    report_schema_version = db.Column(db.Integer, nullable=False, default=1)
    app_min_version = db.Column(db.String(32), nullable=False, default='1.1.0')
    status = db.Column(db.String(32), nullable=False, default='CREATING', index=True)
    file_path = db.Column(db.String(512), nullable=True)
    file_size = db.Column(db.BigInteger, nullable=True)
    file_sha256 = db.Column(db.String(64), nullable=True)
    etag = db.Column(db.String(128), nullable=True)
    record_count = db.Column(db.BigInteger, nullable=False, default=0)
    stream_count = db.Column(db.Integer, nullable=False, default=0)
    start_time_ms = db.Column(db.BigInteger, nullable=True)
    end_time_ms = db.Column(db.BigInteger, nullable=True)
    completed_at = db.Column(db.DateTime, nullable=True)

    session = db.relationship('MonitorMeasurementSession', foreign_keys=[session_id])
