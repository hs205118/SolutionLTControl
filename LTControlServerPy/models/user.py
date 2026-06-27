import uuid
from datetime import datetime, timezone

from extensions import db
from models.base import BaseModel
from flask_login import UserMixin


class User(BaseModel, UserMixin):
    __tablename__ = 'users'

    login_name = db.Column(db.String(64), nullable=False, unique=True)
    original_login_name = db.Column(db.String(64), nullable=True, index=True)
    deleted_at = db.Column(db.DateTime, nullable=True)
    real_name = db.Column(db.String(50), nullable=False)
    email = db.Column(db.String(100), nullable=False)
    password = db.Column(db.String(255), nullable=False)
    status = db.Column(db.SmallInteger, default=2)  # 1=Inactive, 2=Active, 3=Disabled
    mark = db.Column(db.String(200), nullable=True)

    user_roles = db.relationship('UserRole', back_populates='user', lazy='dynamic')

    @property
    def status_name(self):
        if self.is_deleted:
            return '已删除'
        return {1: '未激活', 2: '已激活', 3: '已禁用'}.get(self.status, '未知')

    @property
    def is_admin(self):
        return any(ur.role_id == 1 for ur in self.user_roles.filter_by(is_deleted=False).all())

    @property
    def display_login_name(self):
        if self.is_deleted and self.original_login_name:
            return self.original_login_name
        return self.login_name

    def mark_deleted(self, now=None):
        now = now or datetime.now(timezone.utc)
        original_login_name = self.original_login_name or self.login_name
        self.original_login_name = original_login_name
        self.login_name = self.build_deleted_login_name(self.id)
        self.is_deleted = True
        self.status = 3
        self.deleted_at = now
        self.update_date_time = now
        return original_login_name, self.login_name

    def restore_login_name(self, now=None):
        now = now or datetime.now(timezone.utc)
        restored_login_name = self.original_login_name or self.login_name
        self.login_name = restored_login_name
        self.is_deleted = False
        self.status = 2
        self.deleted_at = None
        self.update_date_time = now
        return restored_login_name

    @staticmethod
    def build_deleted_login_name(user_id):
        return f'__deleted_{user_id}_{uuid.uuid4().hex[:12]}'


class Role(BaseModel):
    __tablename__ = 'roles'

    name = db.Column(db.String(50), nullable=False)
    description = db.Column(db.String(200), nullable=True)


class UserRole(BaseModel):
    __tablename__ = 'user_roles'

    user_id = db.Column(db.Integer, db.ForeignKey('users.id'), nullable=False)
    role_id = db.Column(db.Integer, db.ForeignKey('roles.id'), nullable=False)

    user = db.relationship('User', back_populates='user_roles')
    role = db.relationship('Role')


class Menu(BaseModel):
    __tablename__ = 'menus'

    parent_id = db.Column(db.Integer, default=0)
    type = db.Column(db.SmallInteger, default=0)  # 0=Module, 1=Menu, 2=Button
    name = db.Column(db.String(100), nullable=False)
    url = db.Column(db.String(200), nullable=True)
    order = db.Column(db.Integer, default=0)

    @property
    def type_name(self):
        return {0: '模块', 1: '菜单', 2: '按钮'}.get(self.type, '未知')


class RoleMenu(BaseModel):
    __tablename__ = 'role_menus'

    role_id = db.Column(db.Integer, db.ForeignKey('roles.id'), nullable=False)
    menu_id = db.Column(db.Integer, db.ForeignKey('menus.id'), nullable=False)
