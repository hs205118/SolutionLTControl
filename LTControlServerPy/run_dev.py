# 修改时间：2026-05-27  修改原因：创建使用SQLite的本地开发运行入口，无需MySQL即可测试
"""
本地开发模式启动脚本（使用 SQLite，无需 MySQL）

使用方法:
    python run_dev.py

服务地址: http://127.0.0.1:6688
看板地址: http://127.0.0.1:6688/api/dashboard/board
管理后台: http://127.0.0.1:6688/admin/login
    默认账号: admin / admin123
"""
import os
import sys
from app import create_app
from sqlalchemy.pool import StaticPool
from utils import hash_password

# SQLite 开发配置
DEV_CONFIG = {
    'SQLALCHEMY_DATABASE_URI': 'sqlite:///dev_local.db',
    'SQLALCHEMY_ENGINE_OPTIONS': {
        'connect_args': {'check_same_thread': False},
        'poolclass': StaticPool,
    },
    'RELAY_SHARED_SECRET': 'LTControlRelaySecret2026',
    'SECRET_KEY': 'dev-secret-key',
    'JWT_SECRET_KEY': 'dev-jwt-secret',
    'PAYMENT_FIELD_ENCRYPTION_KEY': 'dev-payment-field-encryption-key',
}

app = create_app(test_config=DEV_CONFIG)

if __name__ == '__main__':
    # 初始化数据库表
    with app.app_context():
        from extensions import db
        db.create_all()

        # 确保存在默认管理员账号（Role id=1 为管理员）
        from models.user import User, Role, UserRole
        import hashlib

        # 创建管理员角色
        admin_role = Role.query.filter_by(id=1, is_deleted=False).first()
        if not admin_role:
            admin_role = Role(name='admin', description='管理员')
            db.session.add(admin_role)
            db.session.flush()

        admin = User.query.filter_by(login_name='admin', is_deleted=False).first()
        if not admin:
            admin = User(
                login_name='admin',
                real_name='管理员',
                email='admin@localhost',
                password=hash_password('admin123'),
                status=2,
            )
            db.session.add(admin)
            db.session.flush()
            # 绑定管理员角色
            ur = UserRole(user_id=admin.id, role_id=admin_role.id)
            db.session.add(ur)
            db.session.commit()
            print('[DEV] 已创建默认管理员: admin / admin123')
        else:
            print('[DEV] 管理员账号已存在: admin')

    print('=' * 56)
    print('  MeterHelper 服务端  [SQLite 开发模式]')
    print('=' * 56)
    print(f'  主页:   http://127.0.0.1:6688/')
    print(f'  看板:   http://127.0.0.1:6688/api/dashboard/board')
    print(f'  后台:   http://127.0.0.1:6688/admin/login')
    print(f'  账号:   admin / admin123')
    print(f'  中转秘钥: LTControlRelaySecret2026')
    print('=' * 56)

    app.run(host='0.0.0.0', port=6688, debug=False, use_reloader=False)
