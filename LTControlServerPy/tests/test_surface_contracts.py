"""Cross-surface contract tests for public, client, and admin entry points."""

from io import BytesIO

import pytest

from extensions import db
from models.log import VerificationCode
from tests.conftest import make_user_code, register_and_login


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _login_admin(client):
    response = client.post(
        '/login',
        data={'login_name': 'admin', 'password': 'admin123'},
        follow_redirects=False,
    )
    assert response.status_code in (302, 303)


@pytest.mark.parametrize(
    ('path', 'success_key'),
    [
        ('/api/verifyServer/verify', 'success'),
        ('/api/privacy/version', 'Success'),
        ('/api/settingConfig/version', 'Success'),
        ('/api/settingConfig/getConfigs', 'success'),
        ('/api/languages/getLanguages', 'success'),
    ],
)
def test_public_catalog_endpoints_return_json(client, path, success_key):
    response = client.get(path)

    assert response.status_code == 200
    assert response.is_json
    assert response.get_json()[success_key] is True


@pytest.mark.parametrize(
    'path',
    [
        '/api/languages/download/not-a-real-pack',
        '/api/settingConfig/download/not-a-real-pack',
    ],
)
def test_missing_public_pack_returns_json_404(client, path):
    response = client.get(path)

    assert response.status_code == 404
    assert response.is_json
    assert response.get_json()['success'] is False


def test_forgot_password_full_flow_and_negative_cases(client, app, monkeypatch):
    user_code = make_user_code('forgot')
    email = f'{user_code}@test.com'
    password = 'OldPass123!'
    new_password = 'NewPass456!'
    register_and_login(client, user_code=user_code, pwd=password)
    monkeypatch.setattr('email_utils.send_verification_email', lambda *_: True)

    missing_email = client.post('/api/auth/forgot_password/send_code', json={})
    assert missing_email.status_code == 200
    assert missing_email.get_json()['Success'] is False

    unknown_email = client.post(
        '/api/auth/forgot_password/send_code',
        json={'Email': 'missing@example.test'},
    )
    assert unknown_email.status_code == 200
    assert unknown_email.get_json()['Success'] is False

    sent = client.post(
        '/api/auth/forgot_password/send_code',
        json={'Email': email},
    )
    assert sent.status_code == 200
    assert sent.get_json()['Success'] is True

    rate_limited = client.post(
        '/api/auth/forgot_password/send_code',
        json={'Email': email},
    )
    assert rate_limited.status_code == 200
    assert rate_limited.get_json()['Success'] is False

    weak_password = client.post(
        '/api/auth/forgot_password/reset',
        json={'Email': email, 'Code': 'wrong-code', 'NewPassword': '123'},
    )
    assert weak_password.get_json()['Success'] is False

    invalid_code = client.post(
        '/api/auth/forgot_password/reset',
        json={'Email': email, 'Code': 'wrong-code', 'NewPassword': new_password},
    )
    assert invalid_code.get_json()['Success'] is False

    with app.app_context():
        verification = (
            VerificationCode.query.filter_by(email=email, used=False)
            .order_by(VerificationCode.id.desc())
            .first()
        )
        code = verification.code

    reset = client.post(
        '/api/auth/forgot_password/reset',
        json={'Email': email, 'Code': code, 'NewPassword': new_password},
    )
    assert reset.status_code == 200
    assert reset.get_json()['Success'] is True

    old_login = client.post(
        '/api/auth/login',
        json={'UserCode': user_code, 'UserPwd': password},
    )
    assert old_login.get_json()['Success'] is False

    new_login = client.post(
        '/api/auth/login',
        json={'UserCode': user_code, 'UserPwd': new_password},
    )
    assert new_login.get_json()['Success'] is True

    reused_code = client.post(
        '/api/auth/forgot_password/reset',
        json={'Email': email, 'Code': code, 'NewPassword': 'ThirdPass789!'},
    )
    assert reused_code.get_json()['Success'] is False


def test_authenticated_profile_and_membership_read_contracts(client):
    _, token = register_and_login(client)
    headers = _auth_header(token)

    profile = client.get('/api/user/profile', headers=headers)
    assert profile.status_code == 200
    assert profile.get_json()['UserId']

    status = client.get('/api/membership/status', headers=headers)
    assert status.status_code == 200
    assert status.get_json()['Data']['IsActive'] is False

    for path in (
        '/api/membership/plans',
        '/api/membership/paymentAccounts',
    ):
        response = client.get(path, headers=headers)
        assert response.status_code == 200, path
        payload = response.get_json()
        assert payload['Success'] is True
        assert isinstance(payload['Data'], list)

    records = client.get('/api/membership/records', headers=headers)
    assert records.status_code == 200
    records_payload = records.get_json()
    assert records_payload['Success'] is True
    assert records_payload['Data']['Items'] == []
    assert records_payload['Data']['Total'] == 0


@pytest.mark.parametrize(
    'path',
    [
        '/api/user/profile',
        '/api/userProfileConfig',
        '/api/deviceRegistry/myDevices',
        '/api/membership/status',
        '/api/membership/plans',
        '/api/membership/paymentAccounts',
        '/api/membership/records',
        '/api/dashboard/streams',
        '/api/monitorBoard/snapshot',
    ],
)
def test_client_private_read_endpoints_reject_missing_token(client, path):
    response = client.get(path)

    assert response.status_code == 401, path
    assert response.is_json


def test_error_log_upload_rejects_missing_file_and_accepts_log(
    client, app, tmp_path
):
    original_dir = app.config['ERROR_LOG_DIR']
    app.config['ERROR_LOG_DIR'] = str(tmp_path)
    try:
        _, token = register_and_login(client)
        headers = _auth_header(token)
        unauthorized = client.post('/api/errorLog/upload', data={'remark': 'no file'})
        assert unauthorized.status_code == 401

        missing = client.post('/api/errorLog/upload', data={'remark': 'no file'}, headers=headers)
        assert missing.status_code == 200
        assert missing.get_json()['Success'] is False

        uploaded = client.post(
            '/api/errorLog/upload',
            data={
                'remark': 'pytest upload',
                'fileName': 'client.log',
                'file': (BytesIO(b'test client error'), 'client.log'),
            },
            content_type='multipart/form-data',
            headers=headers,
        )
        assert uploaded.status_code == 200
        assert uploaded.get_json()['Success'] is True
        assert len(list(tmp_path.iterdir())) == 1

        traversal = client.post(
            '/api/errorLog/upload',
            data={
                'fileName': '../../outside.py',
                'file': (BytesIO(b'unsafe'), 'outside.py'),
            },
            content_type='multipart/form-data',
            headers=headers,
        )
        assert traversal.status_code == 400
    finally:
        app.config['ERROR_LOG_DIR'] = original_dir
        db.session.rollback()


@pytest.mark.parametrize(
    'path',
    [
        '/admin',
        '/users',
        '/privacy_config',
        '/languages',
        '/configs',
        '/error_logs',
        '/run_logs',
        '/collection_records',
        '/inspection_records',
        '/system_settings',
        '/capacity_limits',
        '/rate_limit_config',
        '/monitor_board',
        '/device_bindings',
        '/share_invitations',
        '/membership/usage-capacity',
        '/membership/payment-accounts',
        '/membership/plans',
        '/membership/cards',
        '/membership/card-keys',
        '/membership/config-settings',
        '/membership/records',
    ],
)
def test_admin_pages_render_after_admin_login(client, path):
    _login_admin(client)

    response = client.get(path, follow_redirects=True)

    assert response.status_code == 200, path
    assert 'text/html' in response.content_type


def test_monitor_board_exposes_web_batch_unbind_controls(client):
    _login_admin(client)

    response = client.get('/monitor_board')
    html = response.get_data(as_text=True)

    assert response.status_code == 200
    assert 'id="batchUnbindBtn"' in html
    assert 'id="batchUnbindModal"' in html
    assert 'window.confirmBatchUnbind = async function()' in html
    assert '/api/admin/device_self_unbind/' in html

    embedded_html = client.get('/monitor_board?embed=1').get_data(as_text=True)
    assert 'id="batchUnbindBtn"' not in embedded_html
    assert 'id="batchUnbindModal"' not in embedded_html


def test_api_404_and_405_use_json_error_contract(client):
    missing = client.get('/api/not-a-real-endpoint')
    assert missing.status_code == 404
    assert missing.is_json
    assert missing.get_json()['Success'] is False

    wrong_method = client.get('/api/auth/login')
    assert wrong_method.status_code == 405
    assert wrong_method.is_json
    assert wrong_method.get_json()['Success'] is False
