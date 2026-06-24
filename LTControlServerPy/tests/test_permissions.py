# 修改时间：2026-06-01  修改原因：补充设备授权 CRUD 与导出权限回归测试，覆盖测试计划 TS-PERM/TS-DASH 关键场景
from datetime import datetime, timezone

from tests.conftest import register_and_login, activate_device


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _create_manual_device(client, token: str, name: str = 'Permission Device') -> str:
    response = client.post(
        '/api/deviceRegistry/createManualDevice',
        json={'Name': name},
        headers=_auth_header(token),
    )
    data = response.get_json() or {}
    assert response.status_code == 200 and data.get('Success'), data
    return data['Data']['BusinessDeviceId']


def _upload_measurement(client, token: str, business_device_id: str, value: float = 12.3):
    response = client.post(
        '/api/measurement/upload',
        json={
            'BusinessDeviceId': business_device_id,
            'Measurements': [{
                'DeviceCode': 1,
                'UnitCode': 1,
                'Value': value,
                'ShowValue': str(value),
                'DecimalPlaces': 1,
                'MeasuredAt': datetime.now(timezone.utc).isoformat(),
            }],
        },
        headers=_auth_header(token),
    )
    data = response.get_json() or {}
    assert response.status_code == 200 and data.get('Success'), data


class TestDevicePermissions:
    def test_non_admin_cannot_access_admin_pages(self, client):
        _, token = register_and_login(client)

        response = client.get('/admin', headers=_auth_header(token), follow_redirects=False)
        assert response.status_code in (302, 401, 403)

        api_response = client.get('/api/admin/users', headers=_auth_header(token))
        api_data = api_response.get_json() or {}
        assert api_response.status_code in (401, 403)
        assert api_data.get('Success') is False or api_data.get('flag') is False or api_data.get('msg')

    def test_owner_can_grant_access_by_email(self, client, app):
        with app.app_context():
            _, owner_token = register_and_login(client)
            guest_code, _guest_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='Grant Device')
        response = client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'DeviceId': business_device_id,
                'TargetEmail': f'{guest_code}@test.com',
                'Permissions': ['view', 'download'],
            },
            headers=_auth_header(owner_token),
        )
        data = response.get_json() or {}
        assert response.status_code == 201
        assert data.get('Success'), data
        permission = data['Data']['Permission']
        assert permission['Email'] == f'{guest_code}@test.com'
        assert permission['CanView'] is True
        assert permission['CanDownload'] is True
        assert permission['CanMeasure'] is False

    def test_device_permissions_list_returns_owner_and_guest(self, client, app):
        with app.app_context():
            owner_code, owner_token = register_and_login(client)
            guest_code, _guest_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='Permission List Device')
        client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'BusinessDeviceId': business_device_id,
                'TargetEmail': f'{guest_code}@test.com',
                'Permissions': ['view'],
            },
            headers=_auth_header(owner_token),
        )

        response = client.get(
            f'/api/deviceRegistry/devicePermissions/{business_device_id}',
            headers=_auth_header(owner_token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data
        emails = [item['Email'] for item in data['Data']]
        assert f'{owner_code}@test.com' in emails
        assert f'{guest_code}@test.com' in emails

    def test_granted_user_can_view_stream(self, client, app):
        with app.app_context():
            _, owner_token = register_and_login(client)
            guest_code, guest_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='View Device')
        activate_device(client, owner_token, business_device_id)
        _upload_measurement(client, owner_token, business_device_id, value=45.6)

        client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'BusinessDeviceId': business_device_id,
                'TargetEmail': f'{guest_code}@test.com',
                'Permissions': ['view'],
            },
            headers=_auth_header(owner_token),
        )

        response = client.get(
            f'/api/measurement/stream/{business_device_id}',
            headers=_auth_header(guest_token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data
        assert len(data['Data']) >= 1

    def test_granted_user_without_download_permission_cannot_export(self, client, app):
        with app.app_context():
            _, owner_token = register_and_login(client)
            guest_code, guest_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='Export Permission Device')
        activate_device(client, owner_token, business_device_id)
        _upload_measurement(client, owner_token, business_device_id, value=88.8)

        client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'BusinessDeviceId': business_device_id,
                'TargetEmail': f'{guest_code}@test.com',
                'Permissions': ['view'],
            },
            headers=_auth_header(owner_token),
        )

        response = client.get(
            f'/api/measurement/export/{business_device_id}',
            headers=_auth_header(guest_token),
        )
        data = response.get_json() or {}
        assert response.status_code == 403
        assert data.get('Success') is False
        assert 'download' in (data.get('Message') or '').lower()

    def test_owner_can_revoke_access(self, client, app):
        with app.app_context():
            _, owner_token = register_and_login(client)
            guest_code, guest_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='Revoke Device')
        client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'BusinessDeviceId': business_device_id,
                'TargetEmail': f'{guest_code}@test.com',
                'Permissions': ['view'],
            },
            headers=_auth_header(owner_token),
        )

        guest_user_id = client.get('/api/auth/authToken', headers=_auth_header(guest_token)).get_json()['UserId']
        revoke_response = client.delete(
            f'/api/deviceRegistry/revokeAccess/{business_device_id}/{guest_user_id}',
            headers=_auth_header(owner_token),
        )
        revoke_data = revoke_response.get_json() or {}
        assert revoke_response.status_code == 200
        assert revoke_data.get('Success'), revoke_data

        stream_response = client.get(
            f'/api/measurement/stream/{business_device_id}',
            headers=_auth_header(guest_token),
        )
        assert stream_response.status_code == 403

    def test_non_owner_cannot_grant_access(self, client, app):
        with app.app_context():
            _, owner_token = register_and_login(client)
            other_code, other_token = register_and_login(client)
            target_code, _target_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='Owner Only Device')
        response = client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'BusinessDeviceId': business_device_id,
                'TargetEmail': f'{target_code}@test.com',
                'Permissions': ['view'],
            },
            headers=_auth_header(other_token),
        )
        data = response.get_json() or {}
        assert response.status_code == 403
        assert data.get('Success') is False
        assert 'owner' in (data.get('Message') or '').lower()

    def test_grant_access_to_missing_user_returns_404(self, client, app):
        with app.app_context():
            _, owner_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='Missing User Device')
        response = client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'BusinessDeviceId': business_device_id,
                'TargetEmail': 'missing-user@test.com',
                'Permissions': ['view'],
            },
            headers=_auth_header(owner_token),
        )
        data = response.get_json() or {}
        assert response.status_code == 404
        assert data.get('Success') is False
        assert 'user not found' in (data.get('Message') or '').lower()

    def test_share_relations_returns_guest_and_pending_invitation(self, client, app):
        owner_code, owner_token = register_and_login(client)
        guest_code, _guest_token = register_and_login(client)
        pending_code, _pending_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='Share Relation Device')
        granted = client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'BusinessDeviceId': business_device_id,
                'TargetEmail': f'{guest_code}@test.com',
                'Permissions': ['view', 'download'],
            },
            headers=_auth_header(owner_token),
        )
        assert granted.status_code == 201

        from models.device import Device, DeviceShareInvitation
        from extensions import db
        from models.user import User
        with app.app_context():
            device = Device.query.filter_by(business_device_id=business_device_id, is_deleted=False).first()
            owner = User.query.filter_by(login_name=owner_code, is_deleted=False).first()
            pending_user = User.query.filter_by(login_name=pending_code, is_deleted=False).first()
            invitation = DeviceShareInvitation(device_id=device.id, from_user_id=owner.id, to_user_id=pending_user.id, status='pending')
            db.session.add(invitation)
            db.session.commit()

        response = client.get(
            f'/api/deviceRegistry/deviceShareRelations/{business_device_id}',
            headers=_auth_header(owner_token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data
        assert len(data['Data']['SharedUsers']) == 1
        assert data['Data']['SharedUsers'][0]['Email'] == f'{guest_code}@test.com'
        assert len(data['Data']['PendingInvitations']) == 1
        assert data['Data']['PendingInvitations'][0]['FromLoginName'] == owner_code

    def test_guest_can_list_and_accept_share_invitation(self, client, app):
        owner_code, owner_token = register_and_login(client)
        guest_code, guest_token = register_and_login(client)
        from models.device import Device, DeviceBinding, DeviceShareInvitation
        from models.user import User
        from extensions import db
        with app.app_context():
            device = Device(
                source_type='manual',
                business_device_id='invite-device-001',
                name='Invite Device',
                description='',
                is_manual_created=True,
                is_active=True,
            )
            db.session.add(device)
            db.session.flush()
            owner_user = User.query.filter_by(login_name=owner_code, is_deleted=False).first()
            guest_user = User.query.filter_by(login_name=guest_code, is_deleted=False).first()
            owner_binding = DeviceBinding(
                user_id=owner_user.id,
                device_id=device.id,
                binding_source='manual',
                is_owner=True,
                can_view=True,
                can_measure=True,
                can_delete=True,
                can_download=True,
            )
            invitation = DeviceShareInvitation(
                device_id=device.id,
                from_user_id=owner_user.id,
                to_user_id=guest_user.id,
                status='pending',
            )
            db.session.add(owner_binding)
            db.session.add(invitation)
            db.session.commit()
            invite_id = invitation.id

        list_response = client.get('/api/deviceRegistry/shareInvitations', headers=_auth_header(guest_token))
        list_data = list_response.get_json() or {}
        assert list_response.status_code == 200
        assert list_data.get('Success'), list_data
        assert list_data['Data'][0]['BusinessDeviceId'] == 'invite-device-001'
        assert list_data['Data'][0]['FromLoginName'] == owner_code

        accept_response = client.post(
            f'/api/deviceRegistry/shareInvitations/{invite_id}/accept',
            headers=_auth_header(guest_token),
        )
        accept_data = accept_response.get_json() or {}
        assert accept_response.status_code == 200
        assert accept_data.get('Success'), accept_data

        devices_response = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(guest_token))
        devices_data = devices_response.get_json() or {}
        assert devices_response.status_code == 200
        assert any(item['BusinessDeviceId'] == 'invite-device-001' and item['IsOwner'] is False for item in devices_data['Data'])

    def test_guest_can_reject_share_invitation(self, client, app):
        owner_code, owner_token = register_and_login(client)
        guest_code, guest_token = register_and_login(client)
        from models.device import Device, DeviceBinding, DeviceShareInvitation
        from models.user import User
        from extensions import db
        with app.app_context():
            device = Device(
                source_type='manual',
                business_device_id='invite-device-reject-001',
                name='Invite Reject Device',
                description='',
                is_manual_created=True,
                is_active=True,
            )
            db.session.add(device)
            db.session.flush()
            owner_user = User.query.filter_by(login_name=owner_code, is_deleted=False).first()
            guest_user = User.query.filter_by(login_name=guest_code, is_deleted=False).first()
            owner_binding = DeviceBinding(
                user_id=owner_user.id,
                device_id=device.id,
                binding_source='manual',
                is_owner=True,
                can_view=True,
                can_measure=True,
                can_delete=True,
                can_download=True,
            )
            invitation = DeviceShareInvitation(
                device_id=device.id,
                from_user_id=owner_user.id,
                to_user_id=guest_user.id,
                status='pending',
            )
            db.session.add(owner_binding)
            db.session.add(invitation)
            db.session.commit()
            invite_id = invitation.id

        reject_response = client.post(
            f'/api/deviceRegistry/shareInvitations/{invite_id}/reject',
            headers=_auth_header(guest_token),
        )
        reject_data = reject_response.get_json() or {}
        assert reject_response.status_code == 200
        assert reject_data.get('Success'), reject_data

        list_response = client.get('/api/deviceRegistry/shareInvitations', headers=_auth_header(guest_token))
        list_data = list_response.get_json() or {}
        assert list_response.status_code == 200
        assert list_data.get('Success'), list_data
        target = next(item for item in list_data['Data'] if item['InviteId'] == invite_id)
        assert target['Status'] == 'rejected'

        devices_response = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(guest_token))
        devices_data = devices_response.get_json() or {}
        assert devices_response.status_code == 200
        assert not any(item['BusinessDeviceId'] == 'invite-device-reject-001' for item in devices_data['Data'])

    def test_owner_can_revoke_shared_user_via_share_relation_endpoint(self, client, app):
        owner_code, owner_token = register_and_login(client)
        guest_code, _guest_token = register_and_login(client)

        business_device_id = _create_manual_device(client, owner_token, name='Share Revoke Device')
        granted = client.post(
            '/api/deviceRegistry/grantAccess',
            json={
                'BusinessDeviceId': business_device_id,
                'TargetEmail': f'{guest_code}@test.com',
                'Permissions': ['view'],
            },
            headers=_auth_header(owner_token),
        )
        assert granted.status_code == 201
        target_user_id = granted.get_json()['Data']['Permission']['UserId']

        revoke = client.delete(
            f'/api/deviceRegistry/deviceShareRelations/{business_device_id}/sharedUsers/{target_user_id}',
            headers=_auth_header(owner_token),
        )
        revoke_data = revoke.get_json() or {}
        assert revoke.status_code == 200
        assert revoke_data.get('Success'), revoke_data

        relation = client.get(
            f'/api/deviceRegistry/deviceShareRelations/{business_device_id}',
            headers=_auth_header(owner_token),
        )
        relation_data = relation.get_json() or {}
        assert relation.status_code == 200
        assert relation_data.get('Success'), relation_data
        assert relation_data['Data']['SharedUsers'] == []

    def test_owner_can_cancel_pending_invitation_via_share_relation_endpoint(self, client, app):
        owner_code, owner_token = register_and_login(client)
        pending_code, _pending_token = register_and_login(client)
        from models.device import Device, DeviceShareInvitation
        from models.user import User
        from extensions import db

        business_device_id = _create_manual_device(client, owner_token, name='Invite Cancel Device')
        with app.app_context():
            device = Device.query.filter_by(business_device_id=business_device_id, is_deleted=False).first()
            owner = User.query.filter_by(login_name=owner_code, is_deleted=False).first()
            pending_user = User.query.filter_by(login_name=pending_code, is_deleted=False).first()
            invitation = DeviceShareInvitation(device_id=device.id, from_user_id=owner.id, to_user_id=pending_user.id, status='pending')
            db.session.add(invitation)
            db.session.commit()
            invite_id = invitation.id

        cancel = client.post(
            f'/api/deviceRegistry/deviceShareRelations/{business_device_id}/pendingInvitations/{invite_id}/cancel',
            headers=_auth_header(owner_token),
        )
        cancel_data = cancel.get_json() or {}
        assert cancel.status_code == 200
        assert cancel_data.get('Success'), cancel_data

        relation = client.get(
            f'/api/deviceRegistry/deviceShareRelations/{business_device_id}',
            headers=_auth_header(owner_token),
        )
        relation_data = relation.get_json() or {}
        assert relation.status_code == 200
        assert relation_data.get('Success'), relation_data
        assert relation_data['Data']['PendingInvitations'] == []
