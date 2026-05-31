from datetime import datetime, timezone, timedelta
from extensions import db
from models.base import BaseModel


class ErrorLog(BaseModel):
    __tablename__ = 'error_logs'

    file_name = db.Column(db.String(500), nullable=True)
    file_path = db.Column(db.String(1000), nullable=True)
    file_size = db.Column(db.BigInteger, default=0)
    remark = db.Column(db.String(2000), nullable=True)
    upload_time = db.Column(db.DateTime, default=datetime.utcnow)
    is_processed = db.Column(db.Boolean, default=False)
    processed_time = db.Column(db.DateTime, nullable=True)
    processed_remark = db.Column(db.String(2000), nullable=True)


class LoginLog(BaseModel):
    __tablename__ = 'login_logs'

    user_id = db.Column(db.String(50), nullable=True)
    login_name = db.Column(db.String(50), nullable=True)
    ip = db.Column(db.String(50), nullable=True)
    mac = db.Column(db.String(50), nullable=True)


class PageView(BaseModel):
    __tablename__ = 'page_views'

    user_id = db.Column(db.String(50), nullable=True)
    login_name = db.Column(db.String(50), nullable=True)
    url = db.Column(db.String(500), nullable=True)
    ip = db.Column(db.String(50), nullable=True)


class SyncLog(BaseModel):
    __tablename__ = 'sync_logs'

    sync_time = db.Column(db.DateTime, nullable=True)
    sync_type = db.Column(db.String(20), nullable=True)
    table_name = db.Column(db.String(100), nullable=True)
    user_name = db.Column(db.String(50), nullable=True)
    device_id = db.Column(db.String(100), nullable=True)
    record_count = db.Column(db.Integer, default=0)
    status = db.Column(db.String(20), nullable=True)
    error_message = db.Column(db.Text, nullable=True)
    duration_ms = db.Column(db.BigInteger, default=0)
    details = db.Column(db.Text, nullable=True)


class VerificationCode(db.Model):
    __tablename__ = 'verification_codes'

    id = db.Column(db.Integer, primary_key=True, autoincrement=True)
    email = db.Column(db.String(100), nullable=False, index=True)
    code = db.Column(db.String(10), nullable=False)
    created_at = db.Column(db.DateTime, default=lambda: datetime.now(timezone.utc))
    expires_at = db.Column(db.DateTime, nullable=False)
    used = db.Column(db.Boolean, default=False)

    @property
    def is_expired(self):
        return datetime.now(timezone.utc) > self.expires_at.replace(tzinfo=timezone.utc)


# 修改时间：2026-05-31  修改原因：新增安全审计模型，用于卡密防暴力与支付回调幂等防重放
class CardActivationAttempt(BaseModel):
    __tablename__ = 'card_activation_attempts'

    user_id = db.Column(db.Integer, nullable=True, index=True)
    ip = db.Column(db.String(64), nullable=True, index=True)
    card_hash_prefix = db.Column(db.String(16), nullable=True, index=True)
    success = db.Column(db.Boolean, default=False, nullable=False, index=True)
    reason = db.Column(db.String(80), nullable=True)


class PaymentNotifyEvent(BaseModel):
    __tablename__ = 'payment_notify_events'

    channel = db.Column(db.String(20), nullable=False, index=True)
    event_id = db.Column(db.String(128), nullable=False, unique=True, index=True)
    order_no = db.Column(db.String(64), nullable=True, index=True)
    external_trade_no = db.Column(db.String(120), nullable=True)
    source_ip = db.Column(db.String(64), nullable=True)
    success = db.Column(db.Boolean, default=False, nullable=False, index=True)
    message = db.Column(db.String(255), nullable=True)


class PaymentNotifyIpBlock(BaseModel):
    __tablename__ = 'payment_notify_ip_blocks'

    channel = db.Column(db.String(20), nullable=False, index=True)
    ip = db.Column(db.String(64), nullable=False, index=True)
    block_until = db.Column(db.DateTime, nullable=False, index=True)
    fail_count_window = db.Column(db.Integer, default=0, nullable=False)
    reason = db.Column(db.String(255), nullable=True)
