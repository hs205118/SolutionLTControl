import os
import time
import uuid
from flask import Flask
from werkzeug.exceptions import HTTPException
from sqlalchemy.exc import SQLAlchemyError
from config import Config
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
        if request.path.startswith(('/api/monitorBoard', '/api/dataSync', '/api/measurement')):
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
            db.create_all()
            _migrate_schema(app)
            _seed_data(app)
        except SQLAlchemyError as exc:
            app.logger.exception(
                'Database initialization skipped because the database is unavailable: %s', exc
            )

    app.logger.info('=== Meter Helper Server ready ===')

    # 修改时间：2026-06-16  修改原因：启动 TCP 中转设备接入服务和 IMEI 警告日志
    setup_imei_warning_logger(app)
    if app.config.get('RELAY_TCP_PORT'):
        start_tcp_relay_server(
            app,
            host=app.config.get('RELAY_TCP_HOST', '0.0.0.0'),
            port=app.config['RELAY_TCP_PORT'],
        )
    # 修改时间：2026-06-17  修改原因：启动程序调试→接收调试 TCP 监听服务（默认 5002）
    if app.config.get('DEBUG_RECEIVER_ENABLED') and app.config.get('DEBUG_RECEIVER_TCP_PORT'):
        from api.debug_receiver import start_debug_tcp_receiver_server
        start_debug_tcp_receiver_server(
            app,
            host=app.config.get('DEBUG_RECEIVER_TCP_HOST', '0.0.0.0'),
            port=app.config['DEBUG_RECEIVER_TCP_PORT'],
        )

    return app


def _migrate_schema(app, strict=False):
    """手动迁移：为已有数据库表增加新列（SQLite ALTER TABLE 不支持自动迁移）。"""
    # 修改时间：2026-05-28  修改原因：添加 devices.local_device_id 列（WPF本地设备同步用）
    # 修改时间：2026-05-31  修改原因：迁移逻辑兼容 MySQL/SQLite，支持会员卡统一配置新字段
    try:
        from sqlalchemy import inspect, text
        with db.engine.connect() as conn:
            inspector = inspect(conn)
            dialect = conn.dialect.name
            table_names = set(inspector.get_table_names())

            def _get_cols(table_name: str):
                if table_name not in table_names:
                    return set()
                return {c['name'] for c in inspector.get_columns(table_name)}

            def _exec(sql: str):
                conn.execute(text(sql))

            user_cols = _get_cols('users')
            if 'users' in table_names:
                if dialect == 'mysql':
                    try:
                        _exec("ALTER TABLE users MODIFY login_name VARCHAR(64) NOT NULL")
                    except Exception:
                        app.logger.debug('Schema migration: users.login_name already compatible', exc_info=True)
                if 'original_login_name' not in user_cols:
                    _exec("ALTER TABLE users ADD COLUMN original_login_name VARCHAR(64)")
                    user_cols.add('original_login_name')
                if 'deleted_at' not in user_cols:
                    _exec("ALTER TABLE users ADD COLUMN deleted_at DATETIME")
                    user_cols.add('deleted_at')

            for table_name in ('languages', 'setting_configs'):
                config_cols = _get_cols(table_name)
                if table_name in table_names:
                    bool_type = 'BOOLEAN' if dialect == 'sqlite' else 'TINYINT(1)'
                    if 'is_published' not in config_cols:
                        _exec(f"ALTER TABLE {table_name} ADD COLUMN is_published {bool_type} NOT NULL DEFAULT 1")
                        config_cols.add('is_published')
                    if 'published_at' not in config_cols:
                        _exec(f"ALTER TABLE {table_name} ADD COLUMN published_at DATETIME")
                        config_cols.add('published_at')
                    if 'published_by_user_id' not in config_cols:
                        _exec(f"ALTER TABLE {table_name} ADD COLUMN published_by_user_id INTEGER")
                        config_cols.add('published_by_user_id')

            device_cols = _get_cols('devices')
            if 'devices' in table_names and 'local_device_id' not in device_cols:
                _exec("ALTER TABLE devices ADD COLUMN local_device_id VARCHAR(64)")
                existing_indexes = {idx.get('name') for idx in inspector.get_indexes('devices')}
                if dialect == 'sqlite':
                    _exec(
                        "CREATE UNIQUE INDEX IF NOT EXISTS ix_devices_local_device_id "
                        "ON devices(local_device_id) WHERE local_device_id IS NOT NULL"
                    )
                else:
                    if 'ix_devices_local_device_id' not in existing_indexes:
                        _exec(
                            "CREATE UNIQUE INDEX ix_devices_local_device_id ON devices(local_device_id)"
                        )
                app.logger.info('Schema migrated: devices.local_device_id added')
            if 'devices' in table_names and 'connection_type' not in device_cols:
                # 修改时间：2026-07-06  修改原因：本地配置同步限制需要区分串口和蓝牙，旧库缺少连接类型列时自动补齐。
                _exec("ALTER TABLE devices ADD COLUMN connection_type VARCHAR(20)")
                existing_indexes = {idx.get('name') for idx in inspector.get_indexes('devices')}
                if dialect == 'sqlite':
                    _exec("CREATE INDEX IF NOT EXISTS ix_devices_connection_type ON devices(connection_type)")
                elif 'ix_devices_connection_type' not in existing_indexes:
                    _exec("CREATE INDEX ix_devices_connection_type ON devices(connection_type)")
                device_cols.add('connection_type')

            binding_cols = _get_cols('device_bindings')
            if 'device_bindings' in table_names:
                # 修改时间：2026-06-12  修改原因：旧库缺少设备权限列会导致数据看板绑定中转设备时插入失败
                bool_type = 'BOOLEAN' if dialect == 'sqlite' else 'TINYINT(1)'
                if 'binding_source' not in binding_cols:
                    _exec("ALTER TABLE device_bindings ADD COLUMN binding_source VARCHAR(20) NOT NULL DEFAULT 'manual'")
                if 'is_owner' not in binding_cols:
                    _exec(f"ALTER TABLE device_bindings ADD COLUMN is_owner {bool_type} NOT NULL DEFAULT 1")
                if 'can_view' not in binding_cols:
                    _exec(f"ALTER TABLE device_bindings ADD COLUMN can_view {bool_type} NOT NULL DEFAULT 1")
                if 'can_measure' not in binding_cols:
                    _exec(f"ALTER TABLE device_bindings ADD COLUMN can_measure {bool_type} NOT NULL DEFAULT 1")
                if 'can_delete' not in binding_cols:
                    _exec(f"ALTER TABLE device_bindings ADD COLUMN can_delete {bool_type} NOT NULL DEFAULT 0")
                if 'can_download' not in binding_cols:
                    _exec(f"ALTER TABLE device_bindings ADD COLUMN can_download {bool_type} NOT NULL DEFAULT 1")
                if 'expires_at' not in binding_cols:
                    _exec("ALTER TABLE device_bindings ADD COLUMN expires_at DATETIME")

            stream_cols = _get_cols('device_stream_meta')
            if 'device_stream_meta' in table_names:
                # 修改时间：2026-06-12  修改原因：旧库缺少设备流字段时会导致绑定设备创建流元数据失败
                existing_stream_indexes = {idx.get('name') for idx in inspector.get_indexes('device_stream_meta')}
                if 'stream_id' not in stream_cols:
                    _exec("ALTER TABLE device_stream_meta ADD COLUMN stream_id VARCHAR(64)")
                if 'first_data_time' not in stream_cols:
                    _exec("ALTER TABLE device_stream_meta ADD COLUMN first_data_time DATETIME")
                if 'last_data_time' not in stream_cols:
                    _exec("ALTER TABLE device_stream_meta ADD COLUMN last_data_time DATETIME")
                if 'total_packets' not in stream_cols:
                    if dialect == 'sqlite':
                        _exec("ALTER TABLE device_stream_meta ADD COLUMN total_packets BIGINT NOT NULL DEFAULT 0")
                    else:
                        _exec("ALTER TABLE device_stream_meta ADD COLUMN total_packets BIGINT NOT NULL DEFAULT 0")
                if dialect == 'sqlite':
                    _exec("CREATE INDEX IF NOT EXISTS ix_device_stream_meta_device_id ON device_stream_meta(device_id)")
                    _exec(
                        "CREATE UNIQUE INDEX IF NOT EXISTS ix_device_stream_meta_stream_id "
                        "ON device_stream_meta(stream_id) WHERE stream_id IS NOT NULL"
                    )
                else:
                    if 'ix_device_stream_meta_device_id' not in existing_stream_indexes:
                        _exec("CREATE INDEX ix_device_stream_meta_device_id ON device_stream_meta(device_id)")
                    if 'ix_device_stream_meta_stream_id' not in existing_stream_indexes:
                        _exec("CREATE UNIQUE INDEX ix_device_stream_meta_stream_id ON device_stream_meta(stream_id)")

            relay_cols = _get_cols('relay_ingress_records')
            if 'relay_ingress_records' in table_names and 'session_id' not in relay_cols:
                _exec("ALTER TABLE relay_ingress_records ADD COLUMN session_id INTEGER")
                if dialect == 'sqlite':
                    _exec("CREATE INDEX IF NOT EXISTS ix_relay_ingress_records_session_id ON relay_ingress_records(session_id)")
                else:
                    existing_indexes = {idx.get('name') for idx in inspector.get_indexes('relay_ingress_records')}
                    if 'ix_relay_ingress_records_session_id' not in existing_indexes:
                        _exec("CREATE INDEX ix_relay_ingress_records_session_id ON relay_ingress_records(session_id)")
                app.logger.info('Schema migrated: relay_ingress_records.session_id added')

            measurement_cols = _get_cols('measurement_data')
            if 'measurement_data' in table_names and 'session_id' not in measurement_cols:
                _exec("ALTER TABLE measurement_data ADD COLUMN session_id INTEGER")
                if dialect == 'sqlite':
                    _exec("CREATE INDEX IF NOT EXISTS ix_measurement_data_session_id ON measurement_data(session_id)")
                else:
                    existing_indexes = {idx.get('name') for idx in inspector.get_indexes('measurement_data')}
                    if 'ix_measurement_data_session_id' not in existing_indexes:
                        _exec("CREATE INDEX ix_measurement_data_session_id ON measurement_data(session_id)")
                app.logger.info('Schema migrated: measurement_data.session_id added')

            cat_cols = _get_cols('activation_card_categories')
            if 'activation_card_categories' in table_names:
                if 'duration_value' not in cat_cols:
                    _exec("ALTER TABLE activation_card_categories ADD COLUMN duration_value INTEGER DEFAULT 30")
                if 'duration_unit' not in cat_cols:
                    _exec("ALTER TABLE activation_card_categories ADD COLUMN duration_unit VARCHAR(10) DEFAULT 'day'")
                if 'price_yuan' not in cat_cols:
                    _exec("ALTER TABLE activation_card_categories ADD COLUMN price_yuan NUMERIC(10,2) DEFAULT 0")
                if 'sort_order' not in cat_cols:
                    _exec("ALTER TABLE activation_card_categories ADD COLUMN sort_order INTEGER DEFAULT 0")
                if 'is_active' not in cat_cols:
                    if dialect == 'sqlite':
                        _exec("ALTER TABLE activation_card_categories ADD COLUMN is_active BOOLEAN DEFAULT 1")
                    else:
                        _exec("ALTER TABLE activation_card_categories ADD COLUMN is_active TINYINT(1) DEFAULT 1")

            card_cols = _get_cols('activation_cards')
            if 'activation_cards' in table_names:
                if 'card_name_snapshot' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN card_name_snapshot VARCHAR(100)")
                if 'duration_value_snapshot' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN duration_value_snapshot INTEGER")
                if 'duration_unit_snapshot' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN duration_unit_snapshot VARCHAR(10)")
                if 'duration_days_snapshot' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN duration_days_snapshot INTEGER")
                if 'price_yuan_snapshot' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN price_yuan_snapshot NUMERIC(10,2)")
                if 'is_disabled' not in card_cols:
                    if dialect == 'sqlite':
                        _exec("ALTER TABLE activation_cards ADD COLUMN is_disabled BOOLEAN DEFAULT 0")
                    else:
                        _exec("ALTER TABLE activation_cards ADD COLUMN is_disabled TINYINT(1) DEFAULT 0")
                if 'disabled_at' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN disabled_at DATETIME")
                if 'disabled_by_user_id' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN disabled_by_user_id INTEGER")
                if 'disabled_reason' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN disabled_reason VARCHAR(255)")
                if 'used_by_device_id' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN used_by_device_id INTEGER")
                if 'activation_limit' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN activation_limit INTEGER NOT NULL DEFAULT 1")
                    card_cols.add('activation_limit')
                if 'generation_note' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN generation_note VARCHAR(500)")
                    card_cols.add('generation_note')
                if 'admin_note' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN admin_note VARCHAR(500)")
                    card_cols.add('admin_note')
                if 'plaintext_code_encrypted' not in card_cols:
                    _exec("ALTER TABLE activation_cards ADD COLUMN plaintext_code_encrypted TEXT")
                    card_cols.add('plaintext_code_encrypted')

            if 'activation_card_usages' not in table_names:
                # db.create_all normally creates this table. This block keeps standalone schema migration robust.
                if dialect == 'sqlite':
                    _exec(
                        "CREATE TABLE IF NOT EXISTS activation_card_usages ("
                        "id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "
                        "uid VARCHAR(64) NOT NULL, create_date_time DATETIME, "
                        "update_date_time DATETIME, is_deleted BOOLEAN NOT NULL DEFAULT 0, "
                        "card_id INTEGER NOT NULL, user_id INTEGER NOT NULL, device_id INTEGER, "
                        "membership_record_id INTEGER, activated_at DATETIME NOT NULL, "
                        "expire_before DATETIME, expire_after DATETIME, note VARCHAR(500))"
                    )
                    _exec("CREATE INDEX IF NOT EXISTS ix_activation_card_usages_card_id ON activation_card_usages(card_id)")
                    _exec("CREATE INDEX IF NOT EXISTS ix_activation_card_usages_user_id ON activation_card_usages(user_id)")
                    _exec("CREATE INDEX IF NOT EXISTS ix_activation_card_usages_device_id ON activation_card_usages(device_id)")
                    _exec(
                        "CREATE INDEX IF NOT EXISTS ix_activation_card_usages_card_deleted "
                        "ON activation_card_usages(card_id, is_deleted)"
                    )
                    _exec(
                        "CREATE INDEX IF NOT EXISTS ix_activation_card_usages_device_deleted "
                        "ON activation_card_usages(device_id, is_deleted)"
                    )
                else:
                    _exec(
                        "CREATE TABLE IF NOT EXISTS activation_card_usages ("
                        "id INT NOT NULL AUTO_INCREMENT PRIMARY KEY, "
                        "uid VARCHAR(64) NOT NULL, create_date_time DATETIME, "
                        "update_date_time DATETIME, is_deleted TINYINT(1) NOT NULL DEFAULT 0, "
                        "card_id INT NOT NULL, user_id INT NOT NULL, device_id INT, "
                        "membership_record_id INT, activated_at DATETIME NOT NULL, "
                        "expire_before DATETIME, expire_after DATETIME, note VARCHAR(500), "
                        "KEY ix_activation_card_usages_uid (uid), "
                        "KEY ix_activation_card_usages_card_id (card_id), "
                        "KEY ix_activation_card_usages_user_id (user_id), "
                        "KEY ix_activation_card_usages_device_id (device_id), "
                        "KEY ix_activation_card_usages_card_deleted (card_id, is_deleted), "
                        "KEY ix_activation_card_usages_device_deleted (device_id, is_deleted))"
                    )
                table_names.add('activation_card_usages')

            membership_record_cols = _get_cols('membership_records')
            if 'membership_records' in table_names:
                # 修改时间：2026-06-12  修改原因：旧库缺少支付订单关联列会导致新增会员记录插入失败
                if 'ref_order_id' not in membership_record_cols:
                    _exec("ALTER TABLE membership_records ADD COLUMN ref_order_id INTEGER")
                if 'device_id' not in membership_record_cols:
                    _exec("ALTER TABLE membership_records ADD COLUMN device_id INTEGER")
                    membership_record_cols.add('device_id')
                # 修改时间：2026-06-27  修改原因：数据看板点击设备激活记录时按 device_id 分页查询，旧库缺索引会全表扫描
                membership_record_indexes = {
                    idx.get('name') for idx in inspector.get_indexes('membership_records')
                }
                if dialect == 'sqlite':
                    _exec(
                        "CREATE INDEX IF NOT EXISTS ix_membership_records_device_deleted_id "
                        "ON membership_records(device_id, is_deleted, id)"
                    )
                elif 'ix_membership_records_device_deleted_id' not in membership_record_indexes:
                    _exec(
                        "CREATE INDEX ix_membership_records_device_deleted_id "
                        "ON membership_records(device_id, is_deleted, id)"
                    )

            if 'device_memberships' not in table_names:
                if dialect == 'sqlite':
                    _exec(
                        "CREATE TABLE IF NOT EXISTS device_memberships ("
                        "id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "
                        "uid VARCHAR(64) NOT NULL, create_date_time DATETIME, "
                        "update_date_time DATETIME, is_deleted BOOLEAN NOT NULL DEFAULT 0, "
                        "device_id INTEGER NOT NULL, expire_at DATETIME, "
                        "UNIQUE (device_id))"
                    )
                    _exec("CREATE UNIQUE INDEX IF NOT EXISTS ix_device_memberships_device_id ON device_memberships(device_id)")
                    _exec("CREATE INDEX IF NOT EXISTS ix_device_memberships_uid ON device_memberships(uid)")
                else:
                    _exec(
                        "CREATE TABLE IF NOT EXISTS device_memberships ("
                        "id INT NOT NULL AUTO_INCREMENT PRIMARY KEY, "
                        "uid VARCHAR(64) NOT NULL, create_date_time DATETIME, "
                        "update_date_time DATETIME, is_deleted TINYINT(1) NOT NULL DEFAULT 0, "
                        "device_id INT NOT NULL, expire_at DATETIME, "
                        "UNIQUE KEY uq_device_memberships_device_id (device_id), "
                        "KEY ix_device_memberships_uid (uid), "
                        "KEY ix_device_memberships_is_deleted (is_deleted))"
                    )
                app.logger.info('Schema migrated: device_memberships table ensured')

            pay_account_cols = _get_cols('payment_accounts')
            if 'payment_accounts' in table_names:
                # 修改时间：2026-05-31  修改原因：支付账户升级为商户参数配置，支持回调验签自动激活
                if 'merchant_id' not in pay_account_cols:
                    _exec("ALTER TABLE payment_accounts ADD COLUMN merchant_id VARCHAR(64)")
                if 'app_id' not in pay_account_cols:
                    _exec("ALTER TABLE payment_accounts ADD COLUMN app_id VARCHAR(64)")
                if 'notify_url' not in pay_account_cols:
                    _exec("ALTER TABLE payment_accounts ADD COLUMN notify_url VARCHAR(500)")
                if 'gateway_url' not in pay_account_cols:
                    _exec("ALTER TABLE payment_accounts ADD COLUMN gateway_url VARCHAR(500)")
                if 'cert_serial_no' not in pay_account_cols:
                    _exec("ALTER TABLE payment_accounts ADD COLUMN cert_serial_no VARCHAR(64)")
                if 'api_v3_key' not in pay_account_cols:
                    _exec("ALTER TABLE payment_accounts ADD COLUMN api_v3_key VARCHAR(64)")
                if 'merchant_private_key_pem' not in pay_account_cols:
                    _exec("ALTER TABLE payment_accounts ADD COLUMN merchant_private_key_pem TEXT")
                if 'platform_public_key_pem' not in pay_account_cols:
                    _exec("ALTER TABLE payment_accounts ADD COLUMN platform_public_key_pem TEXT")

            billing_cols = _get_cols('billing_orders')
            if 'billing_orders' in table_names:
                if 'payment_account_id' not in billing_cols:
                    _exec("ALTER TABLE billing_orders ADD COLUMN payment_account_id INTEGER")
                if 'plan_category_id' not in billing_cols:
                    _exec("ALTER TABLE billing_orders ADD COLUMN plan_category_id INTEGER")
                if 'duration_days_snapshot' not in billing_cols:
                    _exec("ALTER TABLE billing_orders ADD COLUMN duration_days_snapshot INTEGER DEFAULT 0")
                if 'order_expire_at' not in billing_cols:
                    _exec("ALTER TABLE billing_orders ADD COLUMN order_expire_at DATETIME")
                if 'paid_amount_cent' not in billing_cols:
                    _exec("ALTER TABLE billing_orders ADD COLUMN paid_amount_cent INTEGER")
                if 'notify_raw' not in billing_cols:
                    _exec("ALTER TABLE billing_orders ADD COLUMN notify_raw TEXT")

            if 'activation_card_categories' in table_names:
                _exec(
                    "UPDATE activation_card_categories "
                    "SET duration_value = COALESCE(duration_value, duration_days, 30), "
                    "duration_unit = COALESCE(duration_unit, 'day'), "
                    "price_yuan = COALESCE(price_yuan, 0), "
                    "sort_order = COALESCE(sort_order, 0), "
                    "is_active = COALESCE(is_active, 1), "
                    "duration_days = COALESCE(duration_days, 30)"
                )

            if 'activation_cards' in table_names and 'activation_card_categories' in table_names:
                _exec(
                    "UPDATE activation_cards "
                    "SET duration_days_snapshot = COALESCE(duration_days_snapshot, "
                    "(SELECT c.duration_days FROM activation_card_categories c WHERE c.id = activation_cards.category_id))"
                )
                _exec(
                    "UPDATE activation_cards "
                    "SET activation_limit = COALESCE(activation_limit, 1)"
                )

            conn.commit()

        from models.user import User
        from account_lifecycle import move_user_scoped_string_data

        renamed_deleted_users = 0
        moved_deleted_user_data = 0
        for user in User.query.filter(User.is_deleted.is_(True)).all():
            if not user.original_login_name:
                user.original_login_name = user.login_name
            if not user.login_name.startswith('__deleted_'):
                user.login_name = User.build_deleted_login_name(user.id)
                renamed_deleted_users += 1
            if not user.deleted_at:
                user.deleted_at = user.update_date_time or user.create_date_time
            move_user_scoped_string_data(
                user.original_login_name,
                user.login_name,
                user.deleted_at or user.update_date_time or user.create_date_time,
            )
            moved_deleted_user_data += 1
        if renamed_deleted_users or moved_deleted_user_data:
            db.session.commit()
            app.logger.info(
                'Schema migrated: renamed %s deleted user login names and isolated %s user data scopes',
                renamed_deleted_users,
                moved_deleted_user_data,
            )

        # 修改时间：2026-05-31  修改原因：把历史明文支付密钥自动迁移为密文，降低数据库泄露风险
        from billing.crypto import encrypt_sensitive_text
        from models.membership import PaymentAccount

        seed = app.config['PAYMENT_FIELD_ENCRYPTION_KEY']
        changed = 0
        for acc in PaymentAccount.query.filter_by(is_deleted=False).all():
            raw_api_v3 = (acc.api_v3_key or '').strip()
            if raw_api_v3 and not raw_api_v3.startswith('enc:v1:'):
                acc.api_v3_key = encrypt_sensitive_text(raw_api_v3, seed)
                changed += 1

            raw_priv = (acc.merchant_private_key_pem or '').strip()
            if raw_priv and not raw_priv.startswith('enc:v1:'):
                acc.merchant_private_key_pem = encrypt_sensitive_text(raw_priv, seed)
                changed += 1

        if changed:
            db.session.commit()
            app.logger.info(f'Schema migrated: encrypted {changed} payment secret fields')

        # 修改时间：2026-06-17  修改原因：撤销旧版“绑定设备自动赠送一年”的历史激活状态，恢复必须手动点击激活
        from membership.service import revoke_stale_auto_bind_grants
        revoked = revoke_stale_auto_bind_grants()
        if revoked:
            db.session.commit()
            app.logger.info(f'Schema migrated: revoked {revoked} auto bind activation grants')

    except Exception as exc:
        app.logger.warning(f'Schema migration warning: {exc}')
        if strict:
            raise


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
