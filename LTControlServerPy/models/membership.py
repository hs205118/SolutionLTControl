# 修改时间：2026-05-30  修改原因：新增会员系统模型：收款账户、套餐、激活卡、激活记录、会员状态
import hashlib
from datetime import datetime, timezone
from extensions import db
from models.base import BaseModel


class PaymentAccount(BaseModel):
    """管理员配置的收款账户（微信/支付宝）"""
    __tablename__ = 'payment_accounts'

    channel = db.Column(db.String(20), nullable=False)          # wechat / alipay
    account_name = db.Column(db.String(100), nullable=False)    # 收款人姓名
    account_number = db.Column(db.String(100), nullable=True)   # 账号/手机号
    # 修改时间：2026-05-31  修改原因：收款配置从“收款码URL”升级为“商户参数+回调验签”
    qr_code_url = db.Column(db.String(500), nullable=True)      # 兼容历史字段，不再用于自动到账
    merchant_id = db.Column(db.String(64), nullable=True)       # 微信: mchid；支付宝: 可存 seller_id
    app_id = db.Column(db.String(64), nullable=True)            # 微信/支付宝 app_id
    notify_url = db.Column(db.String(500), nullable=True)       # 支付平台回调地址
    gateway_url = db.Column(db.String(500), nullable=True)      # 支付网关（支付宝可配置）
    cert_serial_no = db.Column(db.String(64), nullable=True)    # 微信商户证书序列号
    api_v3_key = db.Column(db.String(64), nullable=True)        # 微信 APIv3 密钥（32字节）
    merchant_private_key_pem = db.Column(db.Text, nullable=True)      # 商户私钥 PEM
    platform_public_key_pem = db.Column(db.Text, nullable=True)       # 平台公钥/证书 PEM
    note = db.Column(db.String(500), nullable=True)             # 备注
    is_active = db.Column(db.Boolean, default=True, nullable=False)

    @property
    def channel_name(self):
        return {'wechat': '微信', 'alipay': '支付宝'}.get(self.channel, self.channel)

    def required_fields(self):
        if self.channel == 'wechat':
            return [
                'merchant_id', 'app_id', 'notify_url', 'cert_serial_no',
                'api_v3_key', 'merchant_private_key_pem', 'platform_public_key_pem',
            ]
        if self.channel == 'alipay':
            return ['app_id', 'notify_url', 'merchant_private_key_pem', 'platform_public_key_pem']
        return []

    @property
    def missing_required_fields(self):
        missing = []
        for f in self.required_fields():
            v = getattr(self, f, None)
            if not v or not str(v).strip():
                missing.append(f)
        api_v3_key = (self.api_v3_key or '').strip()
        if (
            self.channel == 'wechat'
            and api_v3_key
            and (not api_v3_key.startswith('enc:v1:'))
            and len(api_v3_key) != 32
        ):
            missing.append('api_v3_key(length=32)')
        return missing

    @property
    def is_merchant_ready(self):
        return len(self.missing_required_fields) == 0


class MembershipPlan(BaseModel):
    """会员套餐：金额对应激活天数"""
    __tablename__ = 'membership_plans'

    name = db.Column(db.String(100), nullable=False)               # 套餐名称，如"月卡"
    amount_yuan = db.Column(db.Numeric(10, 2), nullable=False)     # 金额（元）
    duration_days = db.Column(db.Integer, nullable=False)          # 激活天数
    description = db.Column(db.String(500), nullable=True)         # 套餐说明
    sort_order = db.Column(db.Integer, default=0)
    is_active = db.Column(db.Boolean, default=True, nullable=False)


class ActivationCardCategory(BaseModel):
    """激活卡类别（同一类别下可批量生成多张卡）"""
    __tablename__ = 'activation_card_categories'

    name = db.Column(db.String(100), nullable=False)          # 类别名称
    # 修改时间：2026-05-31  修改原因：统一“激活卡管理+会员套餐”，支持天/月/年时长配置
    duration_value = db.Column(db.Integer, nullable=False, default=30)
    duration_unit = db.Column(db.String(10), nullable=False, default='day')  # day/month/year
    duration_days = db.Column(db.Integer, nullable=False, default=30)         # 兼容历史逻辑
    price_yuan = db.Column(db.Numeric(10, 2), nullable=False, default=0)
    sort_order = db.Column(db.Integer, default=0)
    is_active = db.Column(db.Boolean, default=True, nullable=False)
    description = db.Column(db.String(500), nullable=True)

    @property
    def duration_label_en(self) -> str:
        if self.duration_unit == 'year':
            return f'{self.duration_value} year(s)'
        if self.duration_unit == 'month':
            return f'{self.duration_value} month(s)'
        return f'{self.duration_value} day(s)'


class ActivationCard(BaseModel):
    """激活卡（服务器只存 SHA-256 哈希，明文卡号仅导出时使用，之后不再存储）"""
    __tablename__ = 'activation_cards'

    category_id = db.Column(
        db.Integer, db.ForeignKey('activation_card_categories.id'), nullable=False, index=True
    )
    code_hash = db.Column(db.String(64), nullable=False, unique=True, index=True)  # SHA-256(明文)
    batch_tag = db.Column(db.String(50), nullable=True, index=True)   # 批次标识
    # 修改时间：2026-05-31  修改原因：记录发卡时的不可变基础信息快照，避免后续类别调整影响历史卡信息
    card_name_snapshot = db.Column(db.String(100), nullable=True)
    duration_value_snapshot = db.Column(db.Integer, nullable=True)
    duration_unit_snapshot = db.Column(db.String(10), nullable=True)
    duration_days_snapshot = db.Column(db.Integer, nullable=True)
    price_yuan_snapshot = db.Column(db.Numeric(10, 2), nullable=True)
    # 修改时间：2026-07-08  修改原因：卡密改为“单码多设备额度”，保存生成备注、管理员备注和加密明文便于后台查看
    activation_limit = db.Column(db.Integer, nullable=False, default=1)
    generation_note = db.Column(db.String(500), nullable=True)
    admin_note = db.Column(db.String(500), nullable=True)
    plaintext_code_encrypted = db.Column(db.Text, nullable=True)
    is_used = db.Column(db.Boolean, default=False, nullable=False)
    is_disabled = db.Column(db.Boolean, default=False, nullable=False)
    disabled_at = db.Column(db.DateTime, nullable=True)
    disabled_by_user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True)
    disabled_reason = db.Column(db.String(255), nullable=True)
    used_by_user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True)
    # 修改时间：2026-06-12  修改原因：恢复数据看板设备级激活，记录激活卡使用到哪台设备
    used_by_device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=True)
    used_at = db.Column(db.DateTime, nullable=True)

    category = db.relationship('ActivationCardCategory')
    used_by_user = db.relationship('User', foreign_keys=[used_by_user_id])
    used_by_device = db.relationship('Device', foreign_keys=[used_by_device_id])
    disabled_by_user = db.relationship('User', foreign_keys=[disabled_by_user_id])

    @staticmethod
    def hash_code(plaintext: str) -> str:
        return hashlib.sha256(plaintext.strip().upper().encode('utf-8')).hexdigest()

    @property
    def duration_days_effective(self) -> int:
        if self.duration_days_snapshot and self.duration_days_snapshot > 0:
            return int(self.duration_days_snapshot)
        if self.category and self.category.duration_days:
            return int(self.category.duration_days)
        return 0

    @property
    def activation_limit_effective(self) -> int:
        try:
            value = int(self.activation_limit or 0)
        except (TypeError, ValueError):
            value = 0
        return max(1, value)


class ActivationCardUsage(BaseModel):
    """单个多设备额度卡密的设备/用户消费明细。"""
    __tablename__ = 'activation_card_usages'
    __table_args__ = (
        db.Index('ix_activation_card_usages_card_deleted', 'card_id', 'is_deleted'),
        db.Index('ix_activation_card_usages_device_deleted', 'device_id', 'is_deleted'),
    )

    card_id = db.Column(db.Integer, db.ForeignKey('activation_cards.id'), nullable=False, index=True)
    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=True, index=True)
    membership_record_id = db.Column(
        db.Integer, db.ForeignKey('membership_records.id'), nullable=True, index=True
    )
    activated_at = db.Column(db.DateTime, nullable=False, default=lambda: datetime.now(timezone.utc))
    expire_before = db.Column(db.DateTime, nullable=True)
    expire_after = db.Column(db.DateTime, nullable=True)
    note = db.Column(db.String(500), nullable=True)

    card = db.relationship('ActivationCard')
    user = db.relationship('User', foreign_keys=[user_id])
    device = db.relationship('Device', foreign_keys=[device_id])
    membership_record = db.relationship('MembershipRecord', foreign_keys=[membership_record_id])


class MembershipRecord(BaseModel):
    """会员激活记录（每次激活/续费都生成一条，用于审计和展示）"""
    __tablename__ = 'membership_records'
    __table_args__ = (
        db.Index('ix_membership_records_device_deleted_id', 'device_id', 'is_deleted', 'id'),
    )

    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
    # 修改时间：2026-06-12  修改原因：同一会员记录表兼容用户会员和设备级激活审计
    device_id = db.Column(db.Integer, db.ForeignKey('devices.id'), nullable=True, index=True)
    # card / payment / admin_grant
    activation_type = db.Column(db.String(20), nullable=False, default='card')
    duration_days = db.Column(db.Integer, nullable=False)
    start_date = db.Column(db.DateTime, nullable=False)   # 本次激活从何时开始计算
    end_date = db.Column(db.DateTime, nullable=False)     # 本次激活到期时间
    ref_card_id = db.Column(
        db.Integer, db.ForeignKey('activation_cards.id'), nullable=True
    )
    ref_order_id = db.Column(
        db.Integer, db.ForeignKey('billing_orders.id'), nullable=True
    )
    operator_id = db.Column(
        db.Integer, db.ForeignKey('users.id'), nullable=True   # 管理员手动授予时记录操作者
    )
    note = db.Column(db.String(500), nullable=True)

    user = db.relationship('User', foreign_keys=[user_id])
    device = db.relationship('Device')
    operator = db.relationship('User', foreign_keys=[operator_id])
    ref_card = db.relationship('ActivationCard')
    # 修改时间：2026-05-31  修改原因：激活记录页需展示充值渠道与金额，补充订单关联
    ref_order = db.relationship('BillingOrder', foreign_keys=[ref_order_id])

    @property
    def activation_type_name(self):
        return {
            'card': '激活卡',
            'payment': '在线支付',
            'free_grant': '免费续期',
            'admin_grant': '管理员授予',
        }.get(self.activation_type, self.activation_type)


class DeviceMembership(BaseModel):
    """设备当前激活状态（用于数据看板逐设备激活）。"""
    __tablename__ = 'device_memberships'

    device_id = db.Column(
        db.Integer, db.ForeignKey('devices.id'), nullable=False, unique=True, index=True
    )
    expire_at = db.Column(db.DateTime, nullable=True)

    device = db.relationship('Device')

    @property
    def is_active(self) -> bool:
        if not self.expire_at:
            return False
        exp = self.expire_at
        if exp.tzinfo is None:
            exp = exp.replace(tzinfo=timezone.utc)
        return exp > datetime.now(timezone.utc)

    @property
    def ever_activated(self) -> bool:
        return self.expire_at is not None


class UserMembership(BaseModel):
    """用户当前会员状态（冗余存储，便于快速校验上传权限）"""
    __tablename__ = 'user_memberships'

    user_id = db.Column(
        db.Integer, db.ForeignKey('users.id'), nullable=False, unique=True, index=True
    )
    expire_at = db.Column(db.DateTime, nullable=True)   # None 表示从未激活

    user = db.relationship('User')

    @property
    def is_active(self) -> bool:
        if not self.expire_at:
            return False
        exp = self.expire_at
        if exp.tzinfo is None:
            exp = exp.replace(tzinfo=timezone.utc)
        return exp > datetime.now(timezone.utc)

    @property
    def ever_activated(self) -> bool:
        return self.expire_at is not None
