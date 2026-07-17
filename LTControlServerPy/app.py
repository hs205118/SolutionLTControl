import os
import time
import uuid
from flask import Flask
from werkzeug.exceptions import HTTPException
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy import text
from config import Config, validate_runtime_topology
from extensions import db, login_manager
from logging_config import setup_logging
from gateway_ingest.tcp_server import start_tcp_relay_server, setup_imei_warning_logger, tcp_server_state
from utils import hash_password


def create_app(test_config=None):
    # 修改时间：2026-05-26  修改原因：支持测试配置注入，允许测试使用SQLite而不需要MySQL
    app = Flask(__name__, template_folder='templates', static_folder='static')
    app.config.from_object(Config)
    if test_config:
        app.config.update(test_config)
    elif not app.config.get('TESTING'):
        Config.validate_secrets()
        # 时间：2026-07-16 详细注释：在创建任何数据库连接或后台线程前校验生产拓扑；
        # 影响所有非测试启动入口，让多 worker 配置回退成单进程写入时直接失败，
        # 而不是在生产压力下才暴露 SQLite 多写者问题。
        validate_runtime_topology(app.config)

    # 修改时间：2026-06-24  修改原因：为默认站点会话设置安全属性，避免 Cookie 被前端脚本读取或被跨站请求携带。
    # 说明：这些值仍可通过环境变量覆盖；测试环境默认沿用这里的安全基线，避免不同入口行为不一致。
    app.config.setdefault('SESSION_COOKIE_HTTPONLY', True)
    app.config.setdefault('SESSION_COOKIE_SAMESITE', 'Lax')
    app.config.setdefault('SESSION_COOKIE_SECURE', False)
    app.config.setdefault('REMEMBER_COOKIE_HTTPONLY', True)
    app.config.setdefault('REMEMBER_COOKIE_SAMESITE', 'Lax')
    app.config.setdefault('REMEMBER_COOKIE_SECURE', False)

    # Setup logging
    setup_logging(app)

    # Ensure dirs exist
    os.makedirs(app.config['UPLOAD_DIR'], exist_ok=True)
    os.makedirs(app.config['ERROR_LOG_DIR'], exist_ok=True)
    os.makedirs(app.config['MEASUREMENT_REPORT_DIR'], exist_ok=True)

    # Extensions
    db.init_app(app)
    login_manager.init_app(app)

    @login_manager.user_loader
    def load_user(user_id):
        from models.user import User
        return User.query.filter_by(id=int(user_id), is_deleted=False).first()

    # Blueprints
    from api import register_api_blueprints
    from admin import register_admin_blueprint
    from welcome import welcome_bp
    from help_manual import register_help_blueprint
    register_api_blueprints(app)
    register_admin_blueprint(app)
    app.register_blueprint(welcome_bp)
    register_help_blueprint(app)

    from i18n import resolve_language, ui_message

    @app.context_processor
    def inject_ui_i18n():
        return {
            't': ui_message,
            'current_language': resolve_language(default='zh'),
        }

    @app.route('/language/<language>')
    def set_language(language):
        from flask import redirect, request
        if language not in ('en', 'zh'):
            language = 'zh'
        session['language'] = language
        target = request.args.get('next') or request.referrer or '/'
        response = redirect(target)
        response.set_cookie('language', language, max_age=31536000, samesite='Lax')
        return response
    # Routes stay registered so the administrator can enable docs at runtime.
    # The docs blueprint itself returns 404 while the feature is disabled.
    from api.docs import register_api_docs
    register_api_docs(app)

    # Request logging middleware
    @app.before_request
    def log_request():
        from flask import g, request
        g.request_start_monotonic = time.monotonic()
        # 2026-04-16: Enhanced logging - include content length for upload debugging
        extra = ''
        if request.content_length and request.content_length > 0:
            extra = f' (body={request.content_length}B)'
        app.logger.debug(f'>>> {request.method} {request.path} from {request.remote_addr}{extra}')

    @app.after_request
    def log_response(response):
        from flask import g, request
        if response.mimetype == 'text/html' and not response.direct_passthrough:
            from i18n import translate_legacy_html
            body = response.get_data(as_text=True)
            translated = translate_legacy_html(body)
            if translated != body:
                response.set_data(translated)
        level = 'WARNING' if response.status_code >= 400 else 'DEBUG'
        getattr(app.logger, level.lower())(
            f'<<< {request.method} {request.path} -> {response.status_code}'
        )
        if request.path.startswith(('/api/monitorBoard', '/api/dataSync', '/api/v2', '/api/relayIngest')):
            start = getattr(g, 'request_start_monotonic', None)
            duration_ms = int((time.monotonic() - start) * 1000) if start else -1
            user_id = getattr(g, 'jwt_user_id', '-')
            app.logger.info(
                'api_request path=%s method=%s status=%s duration_ms=%s user_id=%s content_type=%s',
                request.path,
                request.method,
                response.status_code,
                duration_ms,
                user_id,
                response.content_type,
            )
        return response

    @app.errorhandler(Exception)
    def handle_exception(e):
        from flask import request as req
        # 修改时间：2026-05-31  修改原因：保留 Flask/Werkzeug 的标准 HTTP 状态码，避免 404/405 被错误包装成 500
        if isinstance(e, HTTPException):
            if req.path.startswith('/api/'):
                from flask import jsonify
                app.logger.warning(
                    f'HTTP exception on {req.method} {req.path}: {e.code} {e.description}'
                )
                return jsonify(
                    Success=False,
                    Message=e.description,
                    Code=e.name,
                ), e.code
            return e
        # 修改时间：2026-06-24  修改原因：对外隐藏异常详情，避免 SQL、路径、密钥片段等内部信息进入客户端响应。
        # 说明：error_id 会写入服务端日志，前端只拿到通用错误文案，运维可用该 ID 反查完整堆栈。
        error_id = uuid.uuid4().hex
        app.logger.exception(f'Unhandled exception {error_id} on {req.method} {req.path}: {e}')
        from flask import jsonify
        return jsonify(Success=False, Message='Internal Server Error', ErrorId=error_id), 500

    # Create tables
    with app.app_context():
        import models  # noqa - ensure all models loaded
        try:
            init_connection = None
            if db.engine.dialect.name == 'mysql':
                init_connection = db.engine.connect()
                acquired = init_connection.execute(
                    text("SELECT GET_LOCK('ltcontrol_schema_seed_v1', 60)")
                ).scalar()
                if int(acquired or 0) != 1:
                    raise RuntimeError('could not acquire database initialization lock')
            try:
                db.create_all()
                _seed_data(app)
            finally:
                if init_connection is not None:
                    try:
                        init_connection.execute(
                            text("SELECT RELEASE_LOCK('ltcontrol_schema_seed_v1')")
                        )
                    finally:
                        init_connection.close()
            # Only the dedicated writer process may recover/own SQLite writer
            # threads in distributed mode. Local synchronous development keeps
            # the historical embedded recovery behavior.
            if (app.config.get('MEASUREMENT_WRITE_MODE') != 'redis_stream' or
                    app.config.get('PROCESS_ROLE') == 'writer'):
                from storage.recovery import recover_active_session_writers
                recover_active_session_writers(app)
        except SQLAlchemyError as exc:
            app.logger.exception(
                'Database initialization skipped because the database is unavailable: %s', exc
            )

    app.logger.info('=== Meter Helper Server ready ===')

    # 修改时间：2026-06-16  修改原因：启动 TCP 中转设备接入服务和 IMEI 警告日志
    setup_imei_warning_logger(app)
    if app.config.get('START_EMBEDDED_TCP_SERVICES') and app.config.get('RELAY_TCP_PORT'):
        start_tcp_relay_server(
            app,
            host=app.config.get('RELAY_TCP_HOST', '0.0.0.0'),
            port=app.config['RELAY_TCP_PORT'],
        )
    # 修改时间：2026-06-17  修改原因：启动程序调试→接收调试 TCP 监听服务（默认 5002）
    if (app.config.get('START_EMBEDDED_TCP_SERVICES') and
            app.config.get('DEBUG_RECEIVER_ENABLED') and
            app.config.get('DEBUG_RECEIVER_TCP_PORT')):
        from api.debug_receiver import start_debug_tcp_receiver_server
        start_debug_tcp_receiver_server(
            app,
            host=app.config.get('DEBUG_RECEIVER_TCP_HOST', '0.0.0.0'),
            port=app.config['DEBUG_RECEIVER_TCP_PORT'],
        )

    return app


def _seed_data(app):
    from models.user import User, Role, UserRole

    def _config_or_env(key, default):
        return app.config.get(key) or os.environ.get(key, default)

    changed = False

    admin_role = db.session.get(Role, 1)
    if not admin_role:
        admin_role = Role(id=1, name='管理员', description='系统管理员')
        db.session.add(admin_role)
        changed = True
    else:
        if admin_role.name != '管理员':
            admin_role.name = '管理员'
            changed = True
        if admin_role.description != '系统管理员':
            admin_role.description = '系统管理员'
            changed = True
        if admin_role.is_deleted:
            admin_role.is_deleted = False
            changed = True

    user_role = db.session.get(Role, 2)
    if not user_role:
        user_role = Role(id=2, name='普通用户', description='普通用户')
        db.session.add(user_role)
        changed = True
    else:
        if user_role.name != '普通用户':
            user_role.name = '普通用户'
            changed = True
        if user_role.description != '普通用户':
            user_role.description = '普通用户'
            changed = True
        if user_role.is_deleted:
            user_role.is_deleted = False
            changed = True

    admin_login = _config_or_env('ADMIN_LOGIN', 'admin').strip() or 'admin'
    admin_pwd = _config_or_env('ADMIN_PASSWORD', 'admin123')
    admin_email = _config_or_env('ADMIN_EMAIL', 'admin@ltcontrol.com').strip()

    admin = User.query.filter_by(login_name=admin_login).first()
    if not admin:
        admin = User(
            login_name=admin_login,
            real_name='管理员',
            email=admin_email,
            password=hash_password(admin_pwd),
            status=2,
        )
        db.session.add(admin)
        db.session.flush()
        changed = True
        app.logger.info(f'Seeded admin user: {admin_login}')
    else:
        if admin.is_deleted:
            admin.is_deleted = False
            admin.deleted_at = None
            changed = True
        if admin.status != 2:
            admin.status = 2
            changed = True
        if not admin.real_name:
            admin.real_name = '管理员'
            changed = True
        if not admin.email:
            admin.email = admin_email
            changed = True

    admin_binding = UserRole.query.filter_by(user_id=admin.id, role_id=1).first()
    if not admin_binding:
        db.session.add(UserRole(user_id=admin.id, role_id=1))
        changed = True
    elif admin_binding.is_deleted:
        admin_binding.is_deleted = False
        changed = True

    if changed:
        db.session.commit()
        app.logger.info(f'Seed data ensured: admin user {admin_login}')
