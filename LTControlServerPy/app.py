import os
from flask import Flask
from werkzeug.exceptions import HTTPException
from config import Config
from extensions import db, login_manager
from logging_config import setup_logging


def create_app(test_config=None):
    # 修改时间：2026-05-26  修改原因：支持测试配置注入，允许测试使用SQLite而不需要MySQL
    app = Flask(__name__, template_folder='templates', static_folder='static')
    app.config.from_object(Config)
    if test_config:
        app.config.update(test_config)

    # Setup logging
    setup_logging(app)

    # Ensure dirs exist
    os.makedirs(app.config['UPLOAD_DIR'], exist_ok=True)
    os.makedirs(app.config['ERROR_LOG_DIR'], exist_ok=True)

    # Extensions
    db.init_app(app)
    login_manager.init_app(app)

    @login_manager.user_loader
    def load_user(user_id):
        from models.user import User
        return User.query.get(int(user_id))

    # Blueprints
    from api import register_api_blueprints
    from admin import register_admin_blueprint
    from welcome import welcome_bp
    register_api_blueprints(app)
    register_admin_blueprint(app)
    app.register_blueprint(welcome_bp)

    # Request logging middleware
    @app.before_request
    def log_request():
        from flask import request
        # 2026-04-16: Enhanced logging - include content length for upload debugging
        extra = ''
        if request.content_length and request.content_length > 0:
            extra = f' (body={request.content_length}B)'
        app.logger.debug(f'>>> {request.method} {request.path} from {request.remote_addr}{extra}')

    @app.after_request
    def log_response(response):
        from flask import request
        level = 'WARNING' if response.status_code >= 400 else 'DEBUG'
        getattr(app.logger, level.lower())(
            f'<<< {request.method} {request.path} -> {response.status_code}'
        )
        return response

    @app.errorhandler(Exception)
    def handle_exception(e):
        from flask import request as req
        # 修改时间：2026-05-31  修改原因：保留 Flask/Werkzeug 的标准 HTTP 状态码，避免 404/405 被错误包装成 500
        if isinstance(e, HTTPException):
            return e
        # 2026-04-16: Include request path in error log for better debugging
        app.logger.exception(f'Unhandled exception on {req.method} {req.path}: {e}')
        from flask import jsonify
        return jsonify(Success=False, Message=f'Internal Server Error: {str(e)}'), 500

    # Create tables
    with app.app_context():
        import models  # noqa - ensure all models loaded
        db.create_all()
        _migrate_schema(app)
        _seed_data(app)

    app.logger.info('=== Meter Helper Server ready ===')
    return app


def _migrate_schema(app):
    """手动迁移：为已有数据库表增加新列（SQLite ALTER TABLE 不支持自动迁移）。"""
    # 修改时间：2026-05-28  修改原因：添加 devices.local_device_id 列（WPF本地设备同步用）
    try:
        from sqlalchemy import text
        with db.engine.connect() as conn:
            result = conn.execute(text("PRAGMA table_info(devices)"))
            cols = {row[1] for row in result}
            if 'local_device_id' not in cols:
                # SQLite ALTER TABLE ADD COLUMN 不支持 UNIQUE，需单独建索引
                conn.execute(text(
                    "ALTER TABLE devices ADD COLUMN local_device_id VARCHAR(64)"
                ))
                conn.execute(text(
                    "CREATE UNIQUE INDEX IF NOT EXISTS ix_devices_local_device_id "
                    "ON devices(local_device_id) WHERE local_device_id IS NOT NULL"
                ))
                conn.commit()
                app.logger.info('Schema migrated: devices.local_device_id added')
    except Exception as exc:
        app.logger.warning(f'Schema migration warning: {exc}')


def _seed_data(app):
    from models.user import User, Role, UserRole
    from utils import md5_hash

    if Role.query.count() == 0:
        admin_role = Role(name='管理员', description='系统管理员')
        user_role = Role(name='普通用户', description='普通用户')
        db.session.add(admin_role)
        db.session.add(user_role)
        db.session.commit()
        app.logger.info('Seeded roles: 管理员, 普通用户')

    if User.query.count() == 0:
        admin_login = os.environ.get('ADMIN_LOGIN', 'admin')
        admin_pwd = os.environ.get('ADMIN_PASSWORD', 'admin123')
        admin_email = os.environ.get('ADMIN_EMAIL', 'admin@ltcontrol.com')
        admin = User(
            login_name=admin_login,
            real_name='管理员',
            email=admin_email,
            password=md5_hash(admin_pwd),
            status=2,
        )
        db.session.add(admin)
        db.session.flush()

        db.session.add(UserRole(user_id=admin.id, role_id=1))
        db.session.commit()
        app.logger.info(f'Seeded admin user: {admin_login}')
