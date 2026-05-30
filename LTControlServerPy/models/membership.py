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
    qr_code_url = db.Column(db.String(500), nullable=True)      # 收款码图片URL
    note = db.Column(db.String(500), nullable=True)             # 备注
    is_active = db.Column(db.Boolean, default=True, nullable=False)

    @property
    def channel_name(self):
        return {'wechat': '微信', 'alipay': '支付宝'}.get(self.channel, self.channel)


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
    duration_days = db.Column(db.Integer, nullable=False)     # 对应激活天数
    description = db.Column(db.String(500), nullable=True)


class ActivationCard(BaseModel):
    """激活卡（服务器只存 SHA-256 哈希，明文卡号仅导出时使用，之后不再存储）"""
    __tablename__ = 'activation_cards'

    category_id = db.Column(
        db.Integer, db.ForeignKey('activation_card_categories.id'), nullable=False, index=True
    )
    code_hash = db.Column(db.String(64), nullable=False, unique=True, index=True)  # SHA-256(明文)
    batch_tag = db.Column(db.String(50), nullable=True, index=True)   # 批次标识
    is_used = db.Column(db.Boolean, default=False, nullable=False)
    used_by_user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True)
    used_at = db.Column(db.DateTime, nullable=True)

    category = db.relationship('ActivationCardCategory')
    used_by_user = db.relationship('User')

    @staticmethod
    def hash_code(plaintext: str) -> str:
        return hashlib.sha256(plaintext.strip().upper().encode('utf-8')).hexdigest()


class MembershipRecord(BaseModel):
    """会员激活记录（每次激活/续费都生成一条，用于审计和展示）"""
    __tablename__ = 'membership_records'

    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, index=True)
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
    operator = db.relationship('User', foreign_keys=[operator_id])
    ref_card = db.relationship('ActivationCard')

    @property
    def activation_type_name(self):
        return {
            'card': '激活卡',
            'payment': '在线支付',
            'admin_grant': '管理员授予',
        }.get(self.activation_type, self.activation_type)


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
