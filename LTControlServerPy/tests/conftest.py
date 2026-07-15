# 修改时间：2026-05-26  修改原因：pytest 测试基础配置和共用 fixtures
"""
测试公共 fixtures 和辅助函数。
使用 SQLite in-memory 数据库运行，无需 MySQL。
"""
import hashlib
import hmac
import uuid
import tempfile
from datetime import datetime, timezone

import pytest
from sqlalchemy.pool import StaticPool

from app import create_app
from extensions import db as _db
from models.device import ActivationCode

# ---------------------------------------------------------------------------
# Test-specific Flask config (SQLite, no email, fast JWT)
# ---------------------------------------------------------------------------
TEST_CONFIG = {
    'TESTING': True,
    'SQLALCHEMY_DATABASE_URI': 'sqlite:///:memory:',
    'SQLALCHEMY_ENGINE_OPTIONS': {
        'connect_args': {'check_same_thread': False},
        'poolclass': StaticPool,
    },
    'SQLALCHEMY_ECHO': False,
    'SECRET_KEY': 'test-secret-key-for-pytest',
    'JWT_SECRET_KEY': 'test-jwt-secret-key-for-pytest',
    'JWT_ISSUER': 'LTControlServer',
    'JWT_AUDIENCE': 'LTControlServerUsers',
    'JWT_EXPIRY_MINUTES': 60,
    'API_DOCS_ENABLED': True,
    'RELAY_SHARED_SECRET': 'test-relay-shared-secret-12345',
    'PAYMENT_FIELD_ENCRYPTION_KEY': 'test-payment-field-encryption-key',
    'WTF_CSRF_ENABLED': False,
    'ADMIN_LOGIN': 'admin',
    'ADMIN_PASSWORD': 'admin123',
    'ADMIN_EMAIL': 'admin@test.com',
    'CARD_ACTIVATE_FAIL_LIMIT': 5,
    'CARD_ACTIVATE_FAIL_WINDOW_SECONDS': 600,
    'PAYMENT_NOTIFY_MAX_AGE_SECONDS': 300,
    'BILLING_ENABLE_MOCK_PAID': True,
    'ORDER_EXPIRE_MINUTES': 15,
    'PAYMENT_NOTIFY_FAIL_BLOCK_THRESHOLD': 3,
    'PAYMENT_NOTIFY_FAIL_WINDOW_SECONDS': 300,
    'PAYMENT_NOTIFY_BLOCK_SECONDS': 120,
    'MEASUREMENT_REPORT_DIR': tempfile.mkdtemp(prefix='ltcontrol-measurement-reports-'),
    # 单元/接口测试不应随宿主机实时磁盘占用率随机失败。
    'MEASUREMENT_MIN_FREE_RATIO': 0.0,
}


# ---------------------------------------------------------------------------
# Session-scoped app (created once for all tests)
# ---------------------------------------------------------------------------
@pytest.fixture(scope='session')
def app():
    application = create_app(test_config=TEST_CONFIG)
    with application.app_context():
        yield application


# ---------------------------------------------------------------------------
# Function-scoped client + DB cleanup between tests
# ---------------------------------------------------------------------------
@pytest.fixture(scope='function')
def client(app):
    with app.test_client() as c:
        with app.app_context():
            # Roll back any open transaction from the previous test
            _db.session.rollback()
            yield c


# ---------------------------------------------------------------------------
# Helper: generate a unique user code
# ---------------------------------------------------------------------------
def make_user_code(prefix='u') -> str:
    return f'{prefix}{uuid.uuid4().hex[:10]}'


# ---------------------------------------------------------------------------
# Helper: register a new user and return (user_code, token)
# ---------------------------------------------------------------------------
def register_and_login(client, user_code: str = None, pwd: str = 'TestPass1234!'):
    if user_code is None:
        user_code = make_user_code()
    r = client.post('/api/auth/register', json={
        'UserCode': user_code,
        'UserName': user_code,
        'Email': f'{user_code}@test.com',
        'UserPwd': pwd,
    })
    assert r.status_code == 200, f'register HTTP {r.status_code}: {r.data}'
    data = r.get_json()
    assert data.get('Success'), f'register failed: {data}'

    r = client.post('/api/auth/login', json={'UserCode': user_code, 'UserPwd': pwd})
    assert r.status_code == 200
    data = r.get_json()
    assert data.get('Success'), f'login failed: {data}'
    return user_code, data['Token']


# ---------------------------------------------------------------------------
# Helper: activate membership through legacy activation-code API
# ---------------------------------------------------------------------------
def activate_membership(client, app, token: str, duration_days: int = 30, plan: str = 'pytest') -> str:
    # 修改时间：2026-06-17  修改原因：保留旧账号会员接口测试；数据上传同步应改用 activate_device
    code = f'ACT-{uuid.uuid4().hex[:12].upper()}'
    with app.app_context():
        ac = ActivationCode(code=code, plan=plan, duration_days=duration_days)
        _db.session.add(ac)
        _db.session.commit()

    r = client.post(
        '/api/entitlement/activateCode',
        json={'Code': code},
        headers={'Authorization': f'Bearer {token}'},
    )
    data = r.get_json() or {}
    assert r.status_code == 200 and data.get('Success'), f'activate membership failed: {data}'
    return code


# ---------------------------------------------------------------------------
# Helper: activate one concrete device for sync/upload paths
# ---------------------------------------------------------------------------
def activate_device(client, token: str, business_device_id: str) -> dict:
    r = client.post(
        '/api/monitorBoard/activate',
        json={'BusinessDeviceId': business_device_id},
        headers={'Authorization': f'Bearer {token}'},
    )
    data = r.get_json() or {}
    assert r.status_code == 200 and data.get('Success'), f'activate device failed: {data}'
    return data


# ---------------------------------------------------------------------------
# Helper: start a relay measurement session before ingesting remote packets
# ---------------------------------------------------------------------------
def start_measurement(client, token: str, business_device_id: str) -> dict:
    r = client.post(
        '/api/monitorBoard/measurement/start',
        json={'BusinessDeviceId': business_device_id},
        headers={'Authorization': f'Bearer {token}'},
    )
    data = r.get_json() or {}
    assert r.status_code == 200 and data.get('Success'), f'start measurement failed: {data}'
    return data


# 修改时间：2026-07-10  修改原因：远程采集运行中只写 Redis，保存报告后才持久化；
# 端到端用例必须显式保存会话，避免继续按“上传即入库”的旧语义产生误报。
def save_measurement(client, token: str, session_id: int,
                     report_name: str = 'Pytest Relay Report') -> dict:
    r = client.post(
        '/api/monitorBoard/measurement/save',
        json={'SessionId': session_id, 'ReportName': report_name},
        headers={'Authorization': f'Bearer {token}'},
    )
    data = r.get_json() or {}
    assert r.status_code == 200 and data.get('Success'), f'save measurement failed: {data}'
    return data


# ---------------------------------------------------------------------------
# Helper: build a valid 11-byte measurement frame
# ---------------------------------------------------------------------------
def build_frame(device_code: int = 0x01, unit_code: int = 0x01,
                integer_value: int = 123, decimal_places: int = 2,
                is_negative: bool = False) -> bytes:
    """Build a valid 11-byte LT protocol frame.

    Value interpretation:  actual = ±integer_value / 10^decimal_places
    Example: integer_value=123, decimal_places=2  →  1.23
    """
    # Encode 5 decimal digits (most-significant first)
    digits = []
    v = integer_value
    for _ in range(5):
        digits.append(v % 10)
        v //= 10
    digits.reverse()

    flag = decimal_places % 5
    if is_negative:
        flag += 5

    frame = bytearray([
        0x10, 0x08,
        device_code & 0xFF,
        unit_code & 0xFF,
        *digits,
        flag,
    ])
    checksum = sum(frame[1:10]) & 0xFF
    frame.append(checksum)
    return bytes(frame)


# ---------------------------------------------------------------------------
# Helper: compute HMAC-SHA256 relay signature
# ---------------------------------------------------------------------------
def sign_frame(secret: str, timestamp: str, frame_bytes: bytes) -> str:
    mac = hmac.new(secret.encode('utf-8'), digestmod=hashlib.sha256)
    mac.update(timestamp.encode('utf-8'))
    mac.update(b'.')
    mac.update(frame_bytes)
    return mac.hexdigest().lower()


def make_relay_body(hardware_id: str, frame_bytes: bytes,
                    secret: str = TEST_CONFIG['RELAY_SHARED_SECRET']) -> dict:
    """Build the JSON body for /api/relayIngest/upload."""
    timestamp = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
    sig = sign_frame(secret, timestamp, frame_bytes)
    return {
        'HardwareId': hardware_id,
        'PayloadHex': frame_bytes.hex(),
        'Timestamp': timestamp,
        'Signature': sig,
    }


# ---------------------------------------------------------------------------
# Convenience fixture: pre-authenticated client
# ---------------------------------------------------------------------------
@pytest.fixture(scope='function')
def auth_client(client, app):
    """Yields (client, token, user_code) for a freshly registered user."""
    with app.app_context():
        user_code, token = register_and_login(client)
    return client, token, user_code
