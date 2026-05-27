# 修改时间：2026-05-26  修改原因：权益激活模块测试用例
"""
测试 /api/entitlement/* 接口：
- 激活码激活
- 设备访问授权
"""
import uuid
import pytest
from tests.conftest import register_and_login
from extensions import db
from models.device import ActivationCode


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _seed_activation_code(app, code: str, plan: str = 'base', duration_days: int = 30):
    """Insert a test activation code directly into the database."""
    with app.app_context():
        ac = ActivationCode(code=code, plan=plan, duration_days=duration_days)
        db.session.add(ac)
        db.session.commit()


class TestActivateCode:
    """POST /api/entitlement/activateCode"""

    def test_activate_valid_code(self, client, app):
        code = f'ACT-{uuid.uuid4().hex[:12].upper()}'
        _seed_activation_code(app, code, plan='base', duration_days=30)
        _, token = register_and_login(client)
        r = client.post('/api/entitlement/activateCode',
                        json={'Code': code},
                        headers=_auth_header(token))
        data = r.get_json()
        assert data['Success'], data
        d = data['Data']
        assert d['Plan'] == 'base'
        assert d['DurationDays'] == 30
        assert 'ExpireAt' in d

    def test_activate_already_used_code(self, client, app):
        code = f'ACT-{uuid.uuid4().hex[:12].upper()}'
        _seed_activation_code(app, code)
        _, token = register_and_login(client)
        # First activation: should succeed
        r1 = client.post('/api/entitlement/activateCode',
                         json={'Code': code},
                         headers=_auth_header(token))
        assert r1.get_json()['Success']
        # Second activation: should fail (already used)
        r2 = client.post('/api/entitlement/activateCode',
                         json={'Code': code},
                         headers=_auth_header(token))
        assert not r2.get_json()['Success']
        assert 'already used' in r2.get_json().get('Message', '').lower()

    def test_activate_invalid_code(self, client, app):
        _, token = register_and_login(client)
        r = client.post('/api/entitlement/activateCode',
                        json={'Code': 'NO-SUCH-CODE-XYZ'},
                        headers=_auth_header(token))
        assert not r.get_json()['Success']

    def test_activate_empty_code(self, client, app):
        _, token = register_and_login(client)
        r = client.post('/api/entitlement/activateCode',
                        json={'Code': ''},
                        headers=_auth_header(token))
        assert not r.get_json()['Success']

    def test_activate_requires_auth(self, client):
        r = client.post('/api/entitlement/activateCode', json={'Code': 'any'})
        assert r.status_code == 401


class TestGrantDeviceAccess:
    """POST /api/entitlement/grantDeviceAccess"""

    def test_grant_access_to_other_user(self, client, app):
        with app.app_context():
            _, token_owner = register_and_login(client)
            _, token_target = register_and_login(client)

        # Get target user's ID
        r = client.get('/api/auth/authToken', headers=_auth_header(token_target))
        target_user_id = r.get_json()['UserId']

        # Create device as owner
        r_dev = client.post('/api/deviceRegistry/createManualDevice',
                             json={'Name': 'Grant Test Device'},
                             headers=_auth_header(token_owner))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']

        # Grant access
        r = client.post('/api/entitlement/grantDeviceAccess',
                        json={
                            'BusinessDeviceId': bid,
                            'TargetUserId': target_user_id,
                            'CanView': True,
                            'CanMeasure': False,
                            'CanDelete': False,
                            'CanDownload': True,
                        },
                        headers=_auth_header(token_owner))
        data = r.get_json()
        assert data['Success'], data

        # Target user should now see the device in their list
        r_list = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token_target))
        bids = [d['BusinessDeviceId'] for d in r_list.get_json()['Data']]
        assert bid in bids

    def test_grant_requires_ownership(self, client, app):
        """Non-owner should not be able to grant access."""
        with app.app_context():
            _, token_owner = register_and_login(client)
            _, token_other = register_and_login(client)
            _, token_target = register_and_login(client)

        r_target_info = client.get('/api/auth/authToken', headers=_auth_header(token_target))
        target_user_id = r_target_info.get_json()['UserId']

        r_dev = client.post('/api/deviceRegistry/createManualDevice',
                             json={'Name': 'Grant Ownership Device'},
                             headers=_auth_header(token_owner))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']

        # 'other' is not the owner, should fail
        r = client.post('/api/entitlement/grantDeviceAccess',
                        json={'BusinessDeviceId': bid, 'TargetUserId': target_user_id},
                        headers=_auth_header(token_other))
        assert not r.get_json()['Success']

    def test_grant_requires_auth(self, client):
        r = client.post('/api/entitlement/grantDeviceAccess',
                        json={'BusinessDeviceId': 'any', 'TargetUserId': 1})
        assert r.status_code == 401
