import uuid

from data_quota import (
    SCOPE_REMOTE_COLLECTION,
    clear_quota_cache,
    get_quota_decision,
    refresh_quota_stat,
)
from extensions import db
from models.config import SystemConfig
from models.device import Device
from models.measurement import MeasurementData
from models.user import User
from tests.conftest import activate_device, register_and_login


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _admin_login(client):
    response = client.post('/login', data={'login_name': 'admin', 'password': 'admin123'})
    assert response.status_code in (302, 303)


def _measurement(value=1.23):
    return {
        'Value': value,
        'ShowValue': str(value),
        'DeviceCode': 1,
        'UnitCode': 1,
        'DecimalPlaces': 2,
    }


def _set_system_config(category: str, key: str, value: str):
    row = SystemConfig.query.filter_by(category=category, key=key).first()
    if not row:
        row = SystemConfig(category=category, key=key)
        db.session.add(row)
    row.value = value
    db.session.commit()


class TestLocalSerialSyncLimit:
    def test_global_capacity_limits_sync_to_profile_and_user_override_has_priority(self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)
            user = User.query.filter_by(login_name=user_code, is_deleted=False).first()
            assert user is not None

        _admin_login(client)
        saved_global = client.put(
            '/api/admin/capacity_limits/global',
            json={
                'localSerialSyncConfigLimit': 2,
                'dataLimitLocalCollection': 11,
                'dataLimitRemoteCollection': 22,
                'dataLimitInspection': 33,
            },
        )
        assert saved_global.status_code == 200
        assert saved_global.get_json()['flag']

        fetched_profile = client.get('/api/userProfileConfig', headers=_auth_header(token))
        assert fetched_profile.status_code == 200
        profile = fetched_profile.get_json()['ProfileConfig']
        assert profile['localSerialSyncConfigLimit'] == 2
        assert profile['dataLimitLocalCollection'] == 11
        assert profile['dataLimitRemoteCollection'] == 22
        assert profile['dataLimitInspection'] == 33

        fetched_user_limits = client.get(f'/api/admin/users/{user.id}/upload_limits')
        user_limit_data = fetched_user_limits.get_json()['data']
        assert user_limit_data['localSerialSyncConfigLimit'] == 0
        assert user_limit_data['GlobalDefaults']['localSerialSyncConfigLimit'] == 2
        assert user_limit_data['EffectiveLimits']['dataLimitRemoteCollection'] == 22

        overrides_before = client.get('/api/admin/capacity_limits/user_overrides')
        assert overrides_before.status_code == 200
        assert user.id not in [item['user_id'] for item in overrides_before.get_json()['data']]

        search = client.get(f'/api/admin/capacity_limits/users/search?keyword={user_code}')
        assert search.status_code == 200
        search_data = search.get_json()['data']
        assert [item['user_id'] for item in search_data] == [user.id]
        assert search_data[0]['HasOverride'] is False

        saved_override = client.put(
            f'/api/admin/users/{user.id}/upload_limits',
            json={
                'localSerialSyncConfigLimit': 5,
                'dataLimitLocalCollection': 0,
                'dataLimitRemoteCollection': 44,
                'dataLimitInspection': 0,
            },
        )
        assert saved_override.status_code == 200
        assert saved_override.get_json()['flag']

        fetched_profile = client.get('/api/userProfileConfig', headers=_auth_header(token))
        profile = fetched_profile.get_json()['ProfileConfig']
        assert profile['localSerialSyncConfigLimit'] == 5
        assert profile['dataLimitLocalCollection'] == 11
        assert profile['dataLimitRemoteCollection'] == 44
        assert profile['dataLimitInspection'] == 33

        overrides_after = client.get('/api/admin/capacity_limits/user_overrides')
        override_items = [
            item for item in overrides_after.get_json()['data']
            if item['user_id'] == user.id
        ]
        assert len(override_items) == 1
        assert override_items[0]['localSerialSyncConfigLimit'] == 5
        assert override_items[0]['dataLimitRemoteCollection'] == 44

    def test_serial_limit_blocks_only_serial_and_delete_releases_slot(self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)
            user = User.query.filter_by(login_name=user_code, is_deleted=False).first()
            assert user is not None

        _admin_login(client)
        save = client.put(
            f'/api/admin/users/{user.id}/upload_limits',
            json={
                'localSerialSyncConfigLimit': 1,
                'dataLimitLocalCollection': 10,
                'dataLimitRemoteCollection': 20,
                'dataLimitInspection': 30,
            },
        )
        assert save.status_code == 200
        assert save.get_json()['flag']

        fetched_limit = client.get(
            '/api/userProfileConfig',
            headers=_auth_header(token),
        )
        assert fetched_limit.status_code == 200
        profile = fetched_limit.get_json()['ProfileConfig']
        assert profile['localSerialSyncConfigLimit'] == 1
        assert profile['dataLimitLocalCollection'] == 10
        assert profile['dataLimitRemoteCollection'] == 20
        assert profile['dataLimitInspection'] == 30

        first = client.post(
            '/api/deviceRegistry/syncLocalDevice',
            json={
                'LocalDeviceId': f'serial-{uuid.uuid4()}',
                'Name': 'Serial A',
                'ConnectionType': 'serial',
            },
            headers=_auth_header(token),
        )
        first_data = first.get_json() or {}
        assert first.status_code == 200
        assert first_data['Success'], first_data

        second = client.post(
            '/api/deviceRegistry/syncLocalDevice',
            json={
                'LocalDeviceId': f'serial-{uuid.uuid4()}',
                'Name': 'Serial B',
                'ConnectionType': 'serial',
            },
            headers=_auth_header(token),
        )
        second_data = second.get_json() or {}
        assert second.status_code == 409
        assert second_data['Code'] == 'LOCAL_SERIAL_SYNC_LIMIT_EXCEEDED'

        bluetooth = client.post(
            '/api/deviceRegistry/syncLocalDevice',
            json={
                'LocalDeviceId': f'AA:BB:CC:{uuid.uuid4().hex[:6]}',
                'Name': 'Bluetooth A',
                'ConnectionType': 'bluetooth',
            },
            headers=_auth_header(token),
        )
        bluetooth_data = bluetooth.get_json() or {}
        assert bluetooth.status_code == 200
        assert bluetooth_data['Success'], bluetooth_data

        with app.app_context():
            device = Device.query.filter_by(
                business_device_id=first_data['Data']['BusinessDeviceId'],
                is_deleted=False,
            ).first()
            assert device is not None
            # 修改时间：2026-07-06  修改原因：模拟用户在远程删除一个本地同步配置，验证下一次同步会重新释放串口名额。
            device.is_deleted = True
            db.session.commit()

        third = client.post(
            '/api/deviceRegistry/syncLocalDevice',
            json={
                'LocalDeviceId': f'serial-{uuid.uuid4()}',
                'Name': 'Serial C',
                'ConnectionType': 'serial',
            },
            headers=_auth_header(token),
        )
        third_data = third.get_json() or {}
        assert third.status_code == 200
        assert third_data['Success'], third_data


class TestDataQuota:
    def test_remote_collection_blocks_after_hourly_stat_marks_full(self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)
            _set_system_config('data_quota', 'remote_collection_max_records', '1')

        created = client.post(
            '/api/deviceRegistry/createManualDevice',
            json={'Name': 'Quota Device'},
            headers=_auth_header(token),
        )
        created_data = created.get_json() or {}
        assert created_data['Success'], created_data
        business_device_id = created_data['Data']['BusinessDeviceId']
        activate_device(client, token, business_device_id)

        first = client.post(
            '/api/measurement/upload',
            json={'BusinessDeviceId': business_device_id, 'Measurements': [_measurement(1.0)]},
            headers=_auth_header(token),
        )
        assert first.status_code == 200
        assert first.get_json()['Success']

        with app.app_context():
            clear_quota_cache()
            refresh_quota_stat(
                SCOPE_REMOTE_COLLECTION,
                user_code,
                None,
                business_device_id,
                'Quota Device',
            )
            db.session.commit()

        second = client.post(
            '/api/measurement/upload',
            json={'BusinessDeviceId': business_device_id, 'Measurements': [_measurement(2.0)]},
            headers=_auth_header(token),
        )
        second_data = second.get_json() or {}
        assert second.status_code == 409
        assert second_data['Code'] == 'DATA_QUOTA_EXCEEDED'
        assert second_data['CurrentCount'] == 1
        assert second_data['LimitCount'] == 1

        with app.app_context():
            assert MeasurementData.query.filter_by(
                business_device_id=business_device_id,
                is_deleted=False,
            ).count() == 1

    def test_quota_warning_is_returned_above_eighty_percent(self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)
            _set_system_config('data_quota', 'remote_collection_max_records', '10')

        created = client.post(
            '/api/deviceRegistry/createManualDevice',
            json={'Name': 'Warning Device'},
            headers=_auth_header(token),
        )
        business_device_id = (created.get_json() or {})['Data']['BusinessDeviceId']

        with app.app_context():
            device = Device.query.filter_by(business_device_id=business_device_id).first()
            for i in range(8):
                db.session.add(MeasurementData(
                    device_id=device.id,
                    business_device_id=business_device_id,
                    value=float(i),
                    source='direct',
                ))
            db.session.commit()
            clear_quota_cache()
            decision = get_quota_decision(
                SCOPE_REMOTE_COLLECTION,
                user_code,
                None,
                business_device_id,
                'Warning Device',
            )

        assert decision.allowed is True
        assert decision.warning is not None
        assert '80%' in decision.warning
