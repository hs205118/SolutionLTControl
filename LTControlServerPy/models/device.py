from datetime import datetime, timezone
from extensions import db
from models.base import BaseModel


class Device(BaseModel):
    __tablename__ = 'devices'

    # relay/manual/direct
    source_type = db.Column(db.String(20), nullable=False, index=True)
    # stable business id used by mobile/wpf/server dashboard
    business_device_id = db.Column(db.String(64), nullable=False, unique=True, index=True)
    # relay hardware immutable id (IMEI/SN/module id), nullable for manual devices
    hardware_id = db.Column(db.String(100), nullable=True, index=True)
    name = db.Column(db.String(120), nullable=False)
    description = db.Column(db.String(255), nullable=True)
    is_manual_created = db.Column(db.Boolean, default=False, nullable=False)
    is_active = db.Column(db.Boolean, default=True, nullable=False)
    # 修改时间：2026-05-28  修改原因：WPF本地设备同步，存储客户端本地设备唯一ID，防止重复创建
    local_device_id = db.Column(db.String(64), nullable=True, unique=True, index=True)
    # 修改时间：2026-07-06  修改原因：电脑端本地采集同步需要区分串口与蓝牙；串口受同步配置数量限制，蓝牙基于MAC地址不限制。
    connection_type = db.Column(db.String(20), nullable=True, index=True)


class DeviceBinding(BaseModel):
    __tablename__ = 'device_bindings'
    __table_args__ = (
        db.Index('ix_device_bindings_user_deleted', 'user_id', 'is_deleted'),
        db.Index('ix_device_bindings_device_deleted', 'device_id', 'is_deleted'),
    )

    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=False, index=True)
    binding_source = db.Column(db.String(20), nullable=False, default='manual')  # relay/manual/direct
    is_owner = db.Column(db.Boolean, default=True, nullable=False)
    can_view = db.Column(db.Boolean, default=True, nullable=False)
    can_measure = db.Column(db.Boolean, default=True, nullable=False)
    can_delete = db.Column(db.Boolean, default=False, nullable=False)
    can_download = db.Column(db.Boolean, default=True, nullable=False)
    expires_at = db.Column(db.DateTime, nullable=True)

    user = db.relationship('User')
    device = db.relationship('Device')


class DeviceStreamMeta(BaseModel):
    __tablename__ = 'device_stream_meta'

    device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=False, unique=True, index=True)
    stream_id = db.Column(db.String(64), nullable=False, unique=True, index=True)
    first_data_time = db.Column(db.DateTime, nullable=True)
    last_data_time = db.Column(db.DateTime, nullable=True)
    total_packets = db.Column(db.BigInteger, default=0, nullable=False)

    device = db.relationship('Device')


class RelayIngressRecord(BaseModel):
    __tablename__ = 'relay_ingress_records'

    device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=True, index=True)
    session_id = db.Column(db.Integer, db.ForeignKey('monitor_measurement_sessions.id'), nullable=True, index=True)
    hardware_id = db.Column(db.String(100), nullable=False, index=True)
    payload_hex = db.Column(db.Text, nullable=False)
    recv_time = db.Column(db.DateTime, default=lambda: datetime.now(timezone.utc), nullable=False, index=True)
    parse_ok = db.Column(db.Boolean, default=True, nullable=False)
    parse_message = db.Column(db.String(255), nullable=True)

    device = db.relationship('Device')
    session = db.relationship('MonitorMeasurementSession', foreign_keys=[session_id])


# 修改时间：2026-05-28  修改原因：新增设备分享邀请模型，支持用户间设备共享
class DeviceShareInvitation(BaseModel):
    __tablename__ = 'device_share_invitations'

    device_id    = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=False, index=True)
    from_user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    to_user_id   = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    # pending / accepted / rejected / cancelled
    status = db.Column(db.String(20), default='pending', nullable=False, index=True)

    from_user = db.relationship('User', foreign_keys=[from_user_id])
    to_user   = db.relationship('User', foreign_keys=[to_user_id])
    device    = db.relationship('Device')


class ActivationCode(BaseModel):
    __tablename__ = 'activation_codes'

    code = db.Column(db.String(64), nullable=False, unique=True, index=True)
    plan = db.Column(db.String(50), nullable=False, default='base')
    duration_days = db.Column(db.Integer, nullable=False, default=30)
    is_used = db.Column(db.Boolean, default=False, nullable=False)
    used_by_user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True)
    used_at = db.Column(db.DateTime, nullable=True)

    used_by_user = db.relationship('User')


class BillingOrder(BaseModel):
    __tablename__ = 'billing_orders'

    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    order_no = db.Column(db.String(64), nullable=False, unique=True, index=True)
    channel = db.Column(db.String(20), nullable=False)  # wechat/alipay
    # 修改时间：2026-05-31  修改原因：订单新增商户配置与套餐快照，支持支付回调后自动激活会员
    payment_account_id = db.Column(db.Integer, db.ForeignKey('payment_accounts.id'), nullable=True, index=True)
    plan_category_id = db.Column(db.Integer, db.ForeignKey('activation_card_categories.id'), nullable=True, index=True)
    duration_days_snapshot = db.Column(db.Integer, nullable=False, default=0)
    subject = db.Column(db.String(120), nullable=False)
    amount_cent = db.Column(db.Integer, nullable=False, default=0)
    status = db.Column(db.String(20), nullable=False, default='created')
    order_expire_at = db.Column(db.DateTime, nullable=True)
    paid_at = db.Column(db.DateTime, nullable=True)
    paid_amount_cent = db.Column(db.Integer, nullable=True)
    external_trade_no = db.Column(db.String(120), nullable=True)
    notify_raw = db.Column(db.Text, nullable=True)

    user = db.relationship('User')
    payment_account = db.relationship('PaymentAccount', foreign_keys=[payment_account_id])
    plan_category = db.relationship('ActivationCardCategory', foreign_keys=[plan_category_id])
