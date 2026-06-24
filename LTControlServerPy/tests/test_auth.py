# 修改时间：2026-05-26  修改原因：认证模块测试用例
"""
测试 /api/auth/* 全部接口：注册、登录、Token 验证、修改密码等。
"""
import pytest
from tests.conftest import make_user_code, register_and_login
from utils import md5_hash


class TestRegister:
    """POST /api/auth/register"""

    def test_register_success(self, client):
        code = make_user_code()
        r = client.post('/api/auth/register', json={
            'UserCode': code,
            'UserName': f'User {code}',
            'Email': f'{code}@test.com',
            'UserPwd': 'Test1234!',
        })
        assert r.status_code == 200
        data = r.get_json()
        assert data['Success'], data
        assert data.get('Message') in ('注册成功。', 'Registration successful.')

    def test_register_duplicate_username(self, client):
        code = make_user_code()
        body = {'UserCode': code, 'UserName': code, 'Email': f'{code}@test.com', 'UserPwd': 'Test1234!'}
        r1 = client.post('/api/auth/register', json=body)
        assert r1.get_json()['Success']
        r2 = client.post('/api/auth/register', json=body)
        assert not r2.get_json()['Success']
        assert r2.get_json().get('Message') in ('用户名已存在。', 'Username already exists.')

    def test_register_duplicate_email(self, client):
        email = f'{make_user_code()}@test.com'
        code1, code2 = make_user_code(), make_user_code()
        r1 = client.post('/api/auth/register', json={
            'UserCode': code1, 'UserName': code1, 'Email': email, 'UserPwd': 'Test1234!'
        })
        assert r1.get_json()['Success']
        r2 = client.post('/api/auth/register', json={
            'UserCode': code2, 'UserName': code2, 'Email': email, 'UserPwd': 'Test1234!'
        })
        assert not r2.get_json()['Success']

    def test_register_missing_username(self, client):
        r = client.post('/api/auth/register', json={
            'UserCode': '', 'UserName': 'Name', 'UserPwd': 'Test1234!'
        })
        assert not r.get_json()['Success']

    def test_register_missing_password(self, client):
        code = make_user_code()
        r = client.post('/api/auth/register', json={
            'UserCode': code, 'UserName': code, 'UserPwd': ''
        })
        assert not r.get_json()['Success']

    def test_register_no_body(self, client):
        r = client.post('/api/auth/register', data='not json', content_type='text/plain')
        assert r.status_code in (200, 400)
        # Should not crash; either validation error or 400
        data = r.get_json()
        if data:
            assert not data.get('Success', True) or r.status_code >= 400


class TestLogin:
    """POST /api/auth/login"""

    def test_login_success(self, client):
        code, token = register_and_login(client)
        assert token, 'token should not be empty'

    def test_login_returns_user_code(self, client):
        code = make_user_code()
        client.post('/api/auth/register', json={
            'UserCode': code, 'UserName': code, 'UserPwd': 'Pass1234!'
        })
        r = client.post('/api/auth/login', json={'UserCode': code, 'UserPwd': 'Pass1234!'})
        data = r.get_json()
        assert data['Success']
        assert data.get('UserCode') == code
        assert data.get('UserName')

    def test_login_wrong_password(self, client):
        code = make_user_code()
        client.post('/api/auth/register', json={
            'UserCode': code, 'UserName': code, 'UserPwd': 'Pass1234!'
        })
        r = client.post('/api/auth/login', json={'UserCode': code, 'UserPwd': 'WRONGPASS'})
        data = r.get_json()
        assert not data['Success']
        message = data.get('Message', '')
        assert '密码' in message or 'password' in message.lower()

    def test_login_nonexistent_user(self, client):
        r = client.post('/api/auth/login', json={'UserCode': 'no_such_user_xyz', 'UserPwd': 'any'})
        assert not r.get_json()['Success']

    def test_login_empty_credentials(self, client):
        r = client.post('/api/auth/login', json={'UserCode': '', 'UserPwd': ''})
        assert not r.get_json()['Success']

    def test_login_by_email(self, client):
        code = make_user_code()
        email = f'{code}@test.com'
        client.post('/api/auth/register', json={
            'UserCode': code, 'UserName': code, 'Email': email, 'UserPwd': 'Pass1234!'
        })
        r = client.post('/api/auth/login', json={'UserCode': email, 'UserPwd': 'Pass1234!'})
        data = r.get_json()
        assert data['Success'], f'login by email failed: {data}'

    def test_login_upgrades_legacy_md5_password(self, client, app):
        from extensions import db
        from models.user import User

        code = make_user_code()
        client.post('/api/auth/register', json={
            'UserCode': code, 'UserName': code, 'Email': f'{code}@test.com', 'UserPwd': 'Pass1234!'
        })

        with app.app_context():
            user = User.query.filter_by(login_name=code, is_deleted=False).first()
            assert user is not None
            user.password = md5_hash('Pass1234!')
            db.session.commit()

        r = client.post('/api/auth/login', json={'UserCode': code, 'UserPwd': 'Pass1234!'})
        data = r.get_json()
        assert data['Success'], data

        with app.app_context():
            user = User.query.filter_by(login_name=code, is_deleted=False).first()
            assert user is not None
            assert user.password != md5_hash('Pass1234!')


class TestAuthToken:
    """GET /api/auth/authToken"""

    def test_valid_token(self, client):
        _, token = register_and_login(client)
        r = client.get('/api/auth/authToken', headers={'Authorization': f'Bearer {token}'})
        data = r.get_json()
        assert data['Success']
        assert data.get('UserId')
        assert data.get('UserCode')

    def test_missing_token(self, client):
        r = client.get('/api/auth/authToken')
        data = r.get_json()
        assert not data['Success']

    def test_invalid_token_string(self, client):
        r = client.get('/api/auth/authToken', headers={'Authorization': 'Bearer invalid.token.here'})
        assert not r.get_json()['Success']

    def test_malformed_authorization_header(self, client):
        r = client.get('/api/auth/authToken', headers={'Authorization': 'Token abc'})
        assert not r.get_json()['Success']

    def test_expired_token_is_rejected(self, client, app):
        """A token signed with a different key should be rejected."""
        r = client.get('/api/auth/authToken', headers={
            'Authorization': 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
                             'eyJzdWIiOiIxIiwibmFtZSI6IlRlc3QifQ.'
                             'SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c'
        })
        assert not r.get_json()['Success']


class TestAdminUser:
    """Seeded admin user should be accessible."""

    def test_admin_login(self, client):
        r = client.post('/api/auth/login', json={'UserCode': 'admin', 'UserPwd': 'admin123'})
        data = r.get_json()
        assert data['Success'], f'admin login failed: {data}'
        assert data.get('Token')

    def test_non_admin_cannot_login_admin_panel(self, client):
        code = make_user_code('guest')
        client.post('/api/auth/register', json={
            'UserCode': code,
            'UserName': code,
            'Email': f'{code}@test.com',
            'UserPwd': 'Pass1234!',
        })

        response = client.post('/login', data={
            'login_name': code,
            'password': 'Pass1234!',
        }, follow_redirects=True)

        assert response.status_code == 200
        assert '没有管理员权限' in response.get_data(as_text=True)

    def test_query_token_is_not_accepted(self, client, app):
        _, token = register_and_login(client)
        r = client.get('/api/deviceRegistry/myDevices?token=' + token)
        assert r.status_code == 401
