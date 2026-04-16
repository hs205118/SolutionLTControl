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


class SettingConfig(BaseModel):
    __tablename__ = 'setting_configs'

    code = db.Column(db.String(50), nullable=True)
    name = db.Column(db.String(100), nullable=True)
    version = db.Column(db.String(20), nullable=True)
    file_md5 = db.Column(db.String(64), nullable=True)
    file_name = db.Column(db.String(200), nullable=True)
    file_path = db.Column(db.String(500), nullable=True)


class App(BaseModel):
    __tablename__ = 'apps'

    client_app_id = db.Column(db.String(100), nullable=True)
    name = db.Column(db.String(100), nullable=True)
    app_min_version = db.Column(db.Integer, default=0)
