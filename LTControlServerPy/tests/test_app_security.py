"""Security regression tests for app-level defaults."""

from app import create_app


def test_app_sets_safe_cookie_defaults(app):
    """会话 Cookie 默认应具备 HttpOnly 和 SameSite 基线。"""
    assert app.config['SESSION_COOKIE_HTTPONLY'] is True
    assert app.config['SESSION_COOKIE_SAMESITE'] == 'Lax'
    assert app.config['REMEMBER_COOKIE_HTTPONLY'] is True
    assert app.config['REMEMBER_COOKIE_SAMESITE'] == 'Lax'


def test_internal_errors_do_not_leak_details(tmp_path):
    """500 响应只返回通用信息，内部错误内容保留在日志里。"""
    db_path = tmp_path / 'security-test.sqlite'
    error_log_dir = tmp_path / 'error-logs'

    app = create_app(test_config={
        'TESTING': True,
        'SQLALCHEMY_DATABASE_URI': f'sqlite:///{db_path}',
        'SQLALCHEMY_ENGINE_OPTIONS': {
            'connect_args': {'check_same_thread': False},
        },
        'SECRET_KEY': 'security-test-secret-key',
        'JWT_SECRET_KEY': 'security-test-jwt-secret-key',
        'RELAY_SHARED_SECRET': 'security-test-relay-secret',
        'PAYMENT_FIELD_ENCRYPTION_KEY': 'security-test-payment-secret',
        'UPLOAD_DIR': str(tmp_path / 'uploads'),
        'BASE_DIR': str(tmp_path),
        'ERROR_LOG_DIR': str(error_log_dir),
        'DEBUG_RECEIVER_ENABLED': False,
        'RELAY_TCP_PORT': 0,
        'DEBUG_RECEIVER_TCP_PORT': 0,
    })

    @app.get('/_boom')
    def boom():
        raise RuntimeError('secret-sql-detail')

    with app.test_client() as client:
        response = client.get('/_boom')
        data = response.get_json() or {}

    assert response.status_code == 500
    assert data['Success'] is False
    assert data['Message'] == 'Internal Server Error'
    assert data['ErrorId']
    assert 'secret-sql-detail' not in response.get_data(as_text=True)


def test_app_starts_when_database_unavailable(tmp_path):
    """数据库不可达时，应用仍应完成启动并提供基础探活接口。"""
    error_log_dir = tmp_path / 'error-logs'

    app = create_app(test_config={
        'TESTING': True,
        'SQLALCHEMY_DATABASE_URI': 'mysql+pymysql://root:root@127.0.0.1:1/ltcontrol?charset=utf8mb4',
        'SECRET_KEY': 'startup-test-secret-key',
        'JWT_SECRET_KEY': 'startup-test-jwt-secret-key',
        'RELAY_SHARED_SECRET': 'startup-test-relay-secret',
        'PAYMENT_FIELD_ENCRYPTION_KEY': 'startup-test-payment-secret',
        'UPLOAD_DIR': str(tmp_path / 'uploads'),
        'BASE_DIR': str(tmp_path),
        'ERROR_LOG_DIR': str(error_log_dir),
        'DEBUG_RECEIVER_ENABLED': False,
        'RELAY_TCP_PORT': 0,
        'DEBUG_RECEIVER_TCP_PORT': 0,
    })

    with app.test_client() as client:
        response = client.get('/api/verifyServer/verify')

    assert response.status_code == 200
    assert response.get_json() == {'message': 'VerifyPass', 'success': True}
