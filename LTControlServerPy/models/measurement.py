from datetime import datetime, timezone
from extensions import db
from models.base import BaseModel


class MeasurementData(BaseModel):
    __tablename__ = 'measurement_data'
    __table_args__ = (
        db.Index('ix_measurement_data_device_deleted_time', 'device_id', 'is_deleted', 'measured_at'),
    )

    device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=True, index=True)
    session_id = db.Column(db.Integer, db.ForeignKey('monitor_measurement_sessions.id'), nullable=True, index=True)
    business_device_id = db.Column(db.String(64), nullable=False, index=True)
    device_code = db.Column(db.Integer, nullable=True)
    unit_code = db.Column(db.Integer, nullable=True)
    unit_name = db.Column(db.String(200), nullable=True)
    value = db.Column(db.Float, nullable=False, default=0.0)
    show_value = db.Column(db.String(50), nullable=True)
    decimal_places = db.Column(db.Integer, default=0)
    measured_at = db.Column(db.DateTime, nullable=False, default=lambda: datetime.now(timezone.utc), index=True)
    source = db.Column(db.String(20), nullable=False, default='relay')
    raw_packet_hex = db.Column(db.String(100), nullable=True)

    device = db.relationship('Device', foreign_keys=[device_id])
    session = db.relationship('MonitorMeasurementSession', foreign_keys=[session_id])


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
    packet_count = db.Column(db.Integer, nullable=False, default=0)
    min_value = db.Column(db.Float, nullable=True)
    max_value = db.Column(db.Float, nullable=True)
    avg_value = db.Column(db.Float, nullable=True)

    device = db.relationship('Device', foreign_keys=[device_id])
