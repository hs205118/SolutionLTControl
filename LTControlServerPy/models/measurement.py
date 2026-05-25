from datetime import datetime, timezone
from extensions import db
from models.base import BaseModel


class MeasurementData(BaseModel):
    __tablename__ = 'measurement_data'

    device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=True, index=True)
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
