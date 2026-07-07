from extensions import db
from models.base import BaseModel


class Language(BaseModel):
    __tablename__ = 'languages'

    code = db.Column(db.String(20), nullable=True)
    name = db.Column(db.String(100), nullable=True)
    version = db.Column(db.String(20), nullable=True)
    file_md5 = db.Column(db.String(64), nullable=True)
    file_name = db.Column(db.String(200), nullable=True)
    file_path = db.Column(db.String(500), nullable=True)
    is_published = db.Column(db.Boolean, default=True, nullable=False, index=True)
    published_at = db.Column(db.DateTime, nullable=True)
    published_by_user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True)


class SettingConfig(BaseModel):
    __tablename__ = 'setting_configs'

    code = db.Column(db.String(50), nullable=True)
    name = db.Column(db.String(100), nullable=True)
    version = db.Column(db.String(20), nullable=True)
    file_md5 = db.Column(db.String(64), nullable=True)
    file_name = db.Column(db.String(200), nullable=True)
    file_path = db.Column(db.String(500), nullable=True)
    is_published = db.Column(db.Boolean, default=True, nullable=False, index=True)
    published_at = db.Column(db.DateTime, nullable=True)
    published_by_user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True)


class App(BaseModel):
    __tablename__ = 'apps'

    client_app_id = db.Column(db.String(100), nullable=True)
    name = db.Column(db.String(100), nullable=True)
    app_min_version = db.Column(db.Integer, default=0)


class SystemConfig(db.Model):
    """Key-value system configuration stored in DB (e.g. SMTP settings)."""
    __tablename__ = 'system_configs'

    id = db.Column(db.Integer, primary_key=True, autoincrement=True)
    category = db.Column(db.String(50), nullable=False, index=True)
    key = db.Column(db.String(100), nullable=False)
    value = db.Column(db.Text, nullable=True)
    description = db.Column(db.String(500), nullable=True)

    __table_args__ = (db.UniqueConstraint('category', 'key', name='uq_category_key'),)


class UserProfileConfig(BaseModel):
    __tablename__ = 'user_profile_configs'

    # 修改时间：2026-07-06  修改原因：个人中心配置需要按账号同步到同一账号的所有手机设备，单独落表避免和系统配置、语言包配置混在一起。
    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False, unique=True, index=True)
    config_json = db.Column(db.Text, nullable=True)


class DataQuotaStat(BaseModel):
    __tablename__ = 'data_quota_stats'

    # 修改时间：2026-07-06  修改原因：每配置数据量限制不能在每次入库前实时COUNT；按小时统计后持久化并缓存，用于上传路径快速判断是否超额。
    user_code = db.Column(db.String(50), nullable=False, index=True)
    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=True, index=True)
    scope = db.Column(db.String(40), nullable=False, index=True)
    config_key = db.Column(db.String(120), nullable=False, index=True)
    config_label = db.Column(db.String(200), nullable=True)
    record_count = db.Column(db.BigInteger, default=0, nullable=False)
    limit_count = db.Column(db.BigInteger, default=0, nullable=False)
    usage_ratio = db.Column(db.Float, default=0.0, nullable=False)
    is_blocked = db.Column(db.Boolean, default=False, nullable=False, index=True)
    last_calculated_at = db.Column(db.DateTime, nullable=True, index=True)

    __table_args__ = (
        db.UniqueConstraint('user_code', 'scope', 'config_key', name='uq_data_quota_user_scope_key'),
    )
