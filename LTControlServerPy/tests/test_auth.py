# 修改时间：2026-05-26  修改原因：认证模块测试用例
"""
测试 /api/auth/* 全部接口：注册、登录、Token 验证、修改密码等。
"""
from datetime import datetime, timedelta, timezone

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
        assert data.get('Token') == token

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

    def test_expired_cached_token_is_rejected(self, client, app):
        code, _ = register_and_login(client)

        from models.user import User
        from utils import generate_jwt

        with app.app_context():
            user = User.query.filter_by(login_name=code, is_deleted=False).first()
            old_expiry = app.config['JWT_EXPIRY_MINUTES']
            app.config['JWT_EXPIRY_MINUTES'] = -1
            expired_token = generate_jwt(user.id, user.real_name, user.login_name)
            app.config['JWT_EXPIRY_MINUTES'] = old_expiry

        r = client.get('/api/auth/authToken', headers={
            'Authorization': f'Bearer {expired_token}'
        })
        data = r.get_json()
        assert r.status_code == 401
        assert data['Success'] is False
        assert 'Token' not in data


class TestAccountDeletion:
    """Hard-delete account lifecycle."""

    def test_delete_account_requires_password_and_hard_deletes_related_data(self, client, app):
        from extensions import db
        from models.data import DataCollectionPacket, DataCollectionRecord
        from models.device import Device, DeviceBinding, DeviceStreamMeta
        from models.config import DataQuotaStat
        from models.measurement import MeasurementReport, MonitorMeasurementSession
        from models.membership import (
            ActivationCard,
            ActivationCardCategory,
            ActivationCardUsage,
            DeviceMembership,
            MembershipRecord,
            UserMembership,
        )
        from models.user import User
        from sqlalchemy import text

        code, token = register_and_login(client, pwd='OldPass1234!')
        with app.app_context():
            # SQLite 默认不校验外键；此用例显式开启，以复现生产 MySQL 的删除顺序约束。
            db.session.execute(text('PRAGMA foreign_keys = ON'))
            user = User.query.filter_by(login_name=code, is_deleted=False).first()
            user_id = user.id
            device = Device(
                source_type='manual',
                business_device_id=f'{code}-device',
                name='Delete Test Device',
                is_manual_created=True,
            )
            db.session.add(device)
            db.session.flush()
            session = MonitorMeasurementSession(
                device_id=device.id,
                user_id=user.id,
                status='saved',
            )
            collection = DataCollectionRecord(
                uid=f'{code}-record',
                user_code=code,
                show_name='old data',
            )
            card_category = ActivationCardCategory(
                name=f'{code}-category',
                duration_value=30,
                duration_unit='day',
                duration_days=30,
            )
            db.session.add_all([
                DeviceBinding(user_id=user_id, device_id=device.id, is_owner=True),
                DeviceStreamMeta(device_id=device.id, stream_id=f'{code}-stream'),
                DeviceMembership(device_id=device.id),
                UserMembership(user_id=user_id),
                session,
                collection,
                card_category,
                DataQuotaStat(
                    user_code=code,
                    user_id=user_id,
                    scope='local_collection',
                    config_key='delete-test',
                    record_count=1,
                    limit_count=10,
                ),
            ])
            db.session.flush()
            now = datetime.now(timezone.utc)
            card = ActivationCard(
                category_id=card_category.id,
                code_hash=ActivationCard.hash_code(f'{code}-card'),
                activation_limit=1,
                is_used=True,
                used_by_user_id=user_id,
                used_by_device_id=device.id,
                used_at=now,
            )
            membership_record = MembershipRecord(
                user_id=user_id,
                device_id=device.id,
                activation_type='card',
                duration_days=30,
                start_date=now,
                end_date=now + timedelta(days=30),
            )
            db.session.add_all([card, membership_record])
            db.session.flush()
            db.session.add_all([
                MeasurementReport(
                    session_id=session.id,
                    report_version=1,
                    report_schema_version=1,
                    status='READY',
                    record_count=1,
                ),
                DataCollectionPacket(
                    data_collection_record_uid=collection.uid,
                    user_code=code,
                    value=45.6,
                ),
                ActivationCardUsage(
                    card_id=card.id,
                    user_id=user_id,
                    device_id=device.id,
                    membership_record_id=membership_record.id,
                    activated_at=now,
                ),
            ])
            card_id = card.id
            session_id = session.id
            db.session.commit()

        missing_password = client.post(
            '/api/user/deleteAccount',
            json={},
            headers={'Authorization': f'Bearer {token}'},
        )
        assert missing_password.status_code == 400
        assert missing_password.get_json()['Success'] is False

        wrong_password = client.post(
            '/api/user/deleteAccount',
            json={'UserPwd': 'WrongPass123!'},
            headers={'Authorization': f'Bearer {token}'},
        )
        assert wrong_password.status_code == 403
        assert wrong_password.get_json()['Success'] is False
        with app.app_context():
            assert User.query.filter_by(login_name=code, is_deleted=False).first() is not None

        deleted = client.post(
            '/api/user/deleteAccount',
            json={'UserPwd': 'OldPass1234!'},
            headers={'Authorization': f'Bearer {token}'},
        )
        assert deleted.status_code == 200
        assert deleted.get_json()['Success']

        auth = client.get('/api/auth/authToken', headers={'Authorization': f'Bearer {token}'})
        assert not auth.get_json()['Success']

        old_login = client.post('/api/auth/login', json={
            'UserCode': code,
            'UserPwd': 'OldPass1234!',
        })
        assert not old_login.get_json()['Success']

        registered_again = client.post('/api/auth/register', json={
            'UserCode': code,
            'UserName': f'New {code}',
            'Email': f'{code}.new@test.com',
            'UserPwd': 'NewPass1234!',
        })
        assert registered_again.get_json()['Success'], registered_again.get_json()

        with app.app_context():
            assert User.query.filter_by(original_login_name=code).first() is None
            assert DataCollectionRecord.query.filter_by(uid=f'{code}-record').first() is None
            assert DataCollectionPacket.query.filter_by(user_code=code).first() is None
            assert Device.query.filter_by(business_device_id=f'{code}-device').first() is None
            assert DeviceBinding.query.filter_by(user_id=user_id).first() is None
            assert DeviceStreamMeta.query.filter_by(stream_id=f'{code}-stream').first() is None
            assert MeasurementReport.query.filter_by(session_id=session_id).first() is None
            assert MonitorMeasurementSession.query.filter_by(user_id=user_id).first() is None
            assert UserMembership.query.filter_by(user_id=user_id).first() is None
            assert ActivationCardUsage.query.filter_by(user_id=user_id).first() is None
            assert DataQuotaStat.query.filter_by(user_code=code).first() is None
            card = db.session.get(ActivationCard, card_id)
            assert card is not None
            assert card.is_used is False
            assert card.used_by_user_id is None
            assert card.used_by_device_id is None


class TestAdminUser:
    """Seeded admin user should be accessible."""

    def test_admin_login(self, client):
        r = client.post('/api/auth/login', json={'UserCode': 'admin', 'UserPwd': 'admin123'})
        data = r.get_json()
        assert data['Success'], f'admin login failed: {data}'
        assert data.get('Token')

    def test_admin_delete_user_hard_deletes_related_data(self, client, app):
        from extensions import db
        from models.data import DataCollectionPacket, DataCollectionRecord
        from models.device import Device, DeviceBinding, DeviceStreamMeta
        from models.measurement import MeasurementReport, MonitorMeasurementSession
        from models.membership import DeviceMembership, UserMembership
        from models.user import User

        code, _ = register_and_login(client, pwd='OldPass1234!')
        with app.app_context():
            user = User.query.filter_by(login_name=code, is_deleted=False).first()
            user_id = user.id
            device = Device(
                source_type='manual',
                business_device_id=f'{code}-admin-delete-device',
                name='Admin Delete Test Device',
                is_manual_created=True,
            )
            db.session.add(device)
            db.session.flush()
            session = MonitorMeasurementSession(
                device_id=device.id,
                user_id=user.id,
                status='saved',
            )
            collection = DataCollectionRecord(
                uid=f'{code}-admin-delete-record',
                user_code=code,
                show_name='admin delete data',
            )
            db.session.add_all([
                DeviceBinding(user_id=user_id, device_id=device.id, is_owner=True),
                DeviceStreamMeta(device_id=device.id, stream_id=f'{code}-admin-delete-stream'),
                DeviceMembership(device_id=device.id),
                UserMembership(user_id=user_id),
                session,
                collection,
            ])
            db.session.flush()
            db.session.add_all([
                MeasurementReport(
                    session_id=session.id,
                    report_version=1,
                    report_schema_version=1,
                    status='READY',
                    record_count=1,
                ),
                DataCollectionPacket(
                    data_collection_record_uid=collection.uid,
                    user_code=code,
                    value=45.6,
                ),
            ])
            session_id = session.id
            db.session.commit()

        login = client.post('/login', data={'login_name': 'admin', 'password': 'admin123'})
        assert login.status_code in (302, 303)

        deleted = client.post(f'/api/admin/users/{user_id}/delete')
        assert deleted.status_code == 200
        assert deleted.get_json()['flag'], deleted.get_json()

        with app.app_context():
            assert User.query.filter_by(login_name=code).first() is None
            assert DataCollectionRecord.query.filter_by(uid=f'{code}-admin-delete-record').first() is None
            assert DataCollectionPacket.query.filter_by(user_code=code).first() is None
            assert Device.query.filter_by(business_device_id=f'{code}-admin-delete-device').first() is None
            assert DeviceBinding.query.filter_by(user_id=user_id).first() is None
            assert DeviceStreamMeta.query.filter_by(stream_id=f'{code}-admin-delete-stream').first() is None
            assert MeasurementReport.query.filter_by(session_id=session_id).first() is None
            assert MonitorMeasurementSession.query.filter_by(user_id=user_id).first() is None
            assert UserMembership.query.filter_by(user_id=user_id).first() is None

    def test_admin_delete_user_rejects_current_login_user(self, client, app):
        from models.user import User

        login = client.post('/login', data={'login_name': 'admin', 'password': 'admin123'})
        assert login.status_code in (302, 303)

        with app.app_context():
            admin = User.query.filter_by(login_name='admin', is_deleted=False).first()
            admin_id = admin.id

        response = client.post(f'/api/admin/users/{admin_id}/delete')
        data = response.get_json()
        assert response.status_code == 200
        assert data['flag'] is False
        assert '不能删除当前登录账号' in data['msg']

        with app.app_context():
            assert User.query.filter_by(id=admin_id, is_deleted=False).first() is not None

    def test_seed_data_recreates_admin_when_regular_users_exist(self, app):
        from app import _seed_data
        from extensions import db
        from models.user import Role, User, UserRole
        from tests.conftest import make_user_code
        from utils import hash_password

        regular_code = make_user_code('seed')
        with app.app_context():
            admin = User.query.filter_by(login_name='admin').first()
            if admin:
                UserRole.query.filter_by(user_id=admin.id).delete(synchronize_session=False)
                db.session.delete(admin)

            UserRole.query.delete(synchronize_session=False)
            Role.query.delete(synchronize_session=False)
            db.session.add(User(
                login_name=regular_code,
                real_name='Seed Regular',
                email=f'{regular_code}@test.com',
                password=hash_password('Pass1234!'),
                status=2,
            ))
            db.session.commit()

            _seed_data(app)
            _seed_data(app)

            admins = User.query.filter_by(login_name='admin', is_deleted=False).all()
            assert len(admins) == 1
            assert admins[0].is_admin
            assert db.session.get(Role, 1).name == '管理员'
            assert db.session.get(Role, 2).name == '普通用户'
            assert UserRole.query.filter_by(user_id=admins[0].id, role_id=1, is_deleted=False).count() == 1

    def test_non_admin_can_login_user_panel_but_not_admin_functions(self, client):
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
        }, follow_redirects=False)

        assert response.status_code == 302
        assert response.headers['Location'].endswith('/inspection_records')

        user_panel = client.get('/inspection_records')
        panel_html = user_panel.get_data(as_text=True)
        assert user_panel.status_code == 200
        assert '用户数据' in panel_html
        assert '巡检记录' in panel_html
        assert '数据看板' in panel_html
        assert '密码管理' in panel_html
        assert '修改密码' in panel_html
        assert '日志模块' not in panel_html
        assert '程序调试' not in panel_html

        allowed_page = client.get('/change_password')
        assert allowed_page.status_code == 200
        assert '修改密码' in allowed_page.get_data(as_text=True)

        denied_api = client.get('/api/admin/users')
        denied_data = denied_api.get_json() or {}
        assert denied_api.status_code == 403
        assert denied_data.get('flag') is False

    def test_non_admin_web_data_apis_are_scoped_to_current_user(self, client, app):
        from extensions import db
        from models.data import (
            DataCollectionPacket,
            DataCollectionRecord,
            DataInspectionPacket,
            DataInspectionPoint,
            DataInspectionRecord,
        )

        code = make_user_code('guest')
        other_code = make_user_code('other')
        client.post('/api/auth/register', json={
            'UserCode': code,
            'UserName': code,
            'Email': f'{code}@test.com',
            'UserPwd': 'Pass1234!',
        })

        with app.app_context():
            my_collection = DataCollectionRecord(
                uid=f'{code}-collection',
                user_code=code,
                show_name='My Device',
                mt_name='My Material',
            )
            other_collection = DataCollectionRecord(
                uid=f'{other_code}-collection',
                user_code=other_code,
                show_name='Other Device',
                mt_name='Other Material',
            )
            my_packet = DataCollectionPacket(
                data_collection_record_uid=my_collection.uid,
                user_code=code,
                value=12.3,
            )
            my_inspection = DataInspectionRecord(
                uid=f'{code}-inspection',
                user_code=code,
                inspection_name='My Inspection',
                inspection_person=code,
            )
            other_inspection = DataInspectionRecord(
                uid=f'{other_code}-inspection',
                user_code=other_code,
                inspection_name='Other Inspection',
                inspection_person=other_code,
            )
            my_point = DataInspectionPoint(
                uid=f'{code}-point',
                user_code=code,
                data_inspection_record_uid=my_inspection.uid,
                point_name='My Point',
            )
            my_inspection_packet = DataInspectionPacket(
                data_inspection_point_uid=my_point.uid,
                user_code=code,
                value=45.6,
            )
            db.session.add_all([
                my_collection,
                other_collection,
                my_packet,
                my_inspection,
                other_inspection,
                my_point,
                my_inspection_packet,
            ])
            db.session.commit()

        client.post('/login', data={'login_name': code, 'password': 'Pass1234!'})

        collection_response = client.get('/api/admin/collection_records')
        collection_data = collection_response.get_json() or {}
        assert collection_response.status_code == 200
        assert collection_data.get('flag') is True
        assert [item['user_code'] for item in collection_data['data']] == [code]

        inspection_response = client.get('/api/admin/inspection_records')
        inspection_data = inspection_response.get_json() or {}
        assert inspection_response.status_code == 200
        assert inspection_data.get('flag') is True
        assert [item['user_code'] for item in inspection_data['data']] == [code]

    def test_query_token_is_not_accepted(self, client, app):
        _, token = register_and_login(client)
        r = client.get('/api/deviceRegistry/myDevices?token=' + token)
        assert r.status_code == 401


class TestUserProfileConfig:
    """GET/PUT /api/userProfileConfig and auth response profile config sync."""

    def test_profile_config_round_trip_and_auth_payload(self, client):
        code, token = register_and_login(client)
        payload = {
            'useLiteMode': True,
            'enableInspection': False,
            'enableCollectionInspectionGroup': False,
            'enableMonitorBoardGroup': True,
            'enableDataCollection': True,
            'enableServerMonitorDevices': True,
            'enableLocalMonitorDevices': False,
            'syncData': True,
            'deviceQuantity': -1,
            'themeIndex': 1,
            'languageCode': 'zh_CN',
            'configLanguageCode': 'en_US',
            # 修改时间：2026-07-12  修改原因：验证电脑端布局与字号可随个人中心配置完整往返。
            'desktopGridRows': 2,
            'desktopGridColumns': 2,
            'desktopRealtimeFontSize': 64,
        }

        saved = client.put(
            '/api/userProfileConfig',
            json={'Config': payload},
            headers={'Authorization': f'Bearer {token}'},
        )
        assert saved.status_code == 200
        saved_data = saved.get_json()
        assert saved_data['Success']
        assert saved_data['ProfileConfig']['syncData'] is True
        assert saved_data['ProfileConfig']['deviceQuantity'] == -1
        assert saved_data['ProfileConfig']['desktopGridRows'] == 2
        assert saved_data['ProfileConfig']['desktopGridColumns'] == 2
        assert saved_data['ProfileConfig']['desktopRealtimeFontSize'] == 64

        fetched = client.get(
            '/api/userProfileConfig',
            headers={'Authorization': f'Bearer {token}'},
        )
        fetched_data = fetched.get_json()
        assert fetched_data['Success']
        assert fetched_data['ProfileConfig']['languageCode'] == 'zh_CN'

        auth = client.get('/api/auth/authToken', headers={'Authorization': f'Bearer {token}'})
        auth_data = auth.get_json()
        assert auth_data['Success']
        assert auth_data['ProfileConfig']['syncData'] is True

        login = client.post('/api/auth/login', json={'UserCode': code, 'UserPwd': 'TestPass1234!'})
        login_data = login.get_json()
        assert login_data['Success']
        assert login_data['ProfileConfig']['configLanguageCode'] == 'en_US'

    def test_profile_config_ignores_invalid_fields(self, client):
        _, token = register_and_login(client)
        response = client.put(
            '/api/userProfileConfig',
            json={
                'Config': {
                    'syncData': 'yes',
                    'deviceQuantity': 999,
                    'themeIndex': -2,
                    'languageCode': '../../bad',
                    'localSerialSyncConfigLimit': 1,
                    'dataLimitLocalCollection': 10,
                    'dataLimitRemoteCollection': 20,
                    'dataLimitInspection': 30,
                    'enableBleFilter': False,
                    'desktopGridRows': 0,
                    'desktopGridColumns': 3,
                    'desktopRealtimeFontSize': 200,
                }
            },
            headers={'Authorization': f'Bearer {token}'},
        )
        assert response.status_code == 200
        data = response.get_json()
        assert data['Success']
        assert data['ProfileConfig'] == {'enableBleFilter': False}
