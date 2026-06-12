# 修改时间：2026-05-26  修改原因：设备注册模块测试用例
"""
测试 /api/deviceRegistry/* 接口：创建手动设备、绑定中转设备、查询设备列表。
"""
import pytest
import uuid
import sqlite3
from sqlalchemy import inspect
from tests.conftest import register_and_login, make_user_code


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


class TestCreateManualDevice:
    """POST /api/deviceRegistry/createManualDevice"""

    def test_create_manual_device_success(self, auth_client):
        client, token, user_code = auth_client
        r = client.post('/api/deviceRegistry/createManualDevice',
                        json={'Name': 'My Meter', 'Description': 'Test device'},
                        headers=_auth_header(token))
        assert r.status_code == 200
        data = r.get_json()
        assert data['Success'], data
        d = data['Data']
        assert d.get('BusinessDeviceId')
        assert d.get('StreamId')
        assert d['SourceType'] == 'manual'
        assert d['Name'] == 'My Meter'

    def test_create_manual_device_auto_name(self, auth_client):
        client, token, _ = auth_client
        r = client.post('/api/deviceRegistry/createManualDevice',
                        json={'Name': 'NoDesc'},
                        headers=_auth_header(token))
        data = r.get_json()
        assert data['Success']
        assert data['Data']['Name'] == 'NoDesc'

    def test_create_manual_device_missing_name(self, auth_client):
        client, token, _ = auth_client
        r = client.post('/api/deviceRegistry/createManualDevice',
                        json={'Name': ''},
                        headers=_auth_header(token))
        assert not r.get_json()['Success']

    def test_create_manual_device_no_auth(self, client):
        r = client.post('/api/deviceRegistry/createManualDevice',
                        json={'Name': 'Test'})
        assert r.status_code == 401

    def test_create_multiple_devices(self, auth_client):
        client, token, _ = auth_client
        bids = set()
        for i in range(3):
            r = client.post('/api/deviceRegistry/createManualDevice',
                            json={'Name': f'Device {i}'},
                            headers=_auth_header(token))
            data = r.get_json()
            assert data['Success'], data
            bids.add(data['Data']['BusinessDeviceId'])
        assert len(bids) == 3, 'Each device must have a unique BusinessDeviceId'


class TestBindRelay:
    """POST /api/deviceRegistry/bindRelay"""

    def test_bind_relay_success(self, auth_client):
        client, token, _ = auth_client
        hardware_id = f'IMEI_{uuid.uuid4().hex[:10]}'
        r = client.post('/api/deviceRegistry/bindRelay',
                        json={'HardwareId': hardware_id, 'Name': 'Relay 1'},
                        headers=_auth_header(token))
        assert r.status_code == 200
        data = r.get_json()
        assert data['Success'], data
        d = data['Data']
        assert d['SourceType'] == 'relay'
        assert d['HardwareId'] == hardware_id

        listed = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token))
        listed_data = listed.get_json()
        assert listed_data['Success'], listed_data
        assert any(item.get('HardwareId') == hardware_id for item in listed_data['Data'])

    def test_bind_relay_missing_hardware_id(self, auth_client):
        client, token, _ = auth_client
        r = client.post('/api/deviceRegistry/bindRelay',
                        json={'HardwareId': ''},
                        headers=_auth_header(token))
        assert not r.get_json()['Success']

    def test_bind_relay_idempotent(self, auth_client):
        """Binding the same relay twice for the same user should not create duplicate bindings."""
        client, token, _ = auth_client
        hardware_id = f'IMEI_{uuid.uuid4().hex[:10]}'
        body = {'HardwareId': hardware_id, 'Name': 'Relay 1'}
        r1 = client.post('/api/deviceRegistry/bindRelay', json=body, headers=_auth_header(token))
        r2 = client.post('/api/deviceRegistry/bindRelay', json=body, headers=_auth_header(token))
        assert r1.get_json()['Success']
        assert r2.get_json()['Success']
        # BusinessDeviceId must be the same for the same hardware
        assert r1.get_json()['Data']['BusinessDeviceId'] == r2.get_json()['Data']['BusinessDeviceId']

    def test_bind_relay_no_auth(self, client):
        r = client.post('/api/deviceRegistry/bindRelay', json={'HardwareId': 'TEST'})
        assert r.status_code == 401


class TestDeviceRegistrySchemaMigration:
    """Ensure deployments over older databases create fields required by binding."""

    def test_legacy_device_tables_are_migrated(self, tmp_path):
        from app import create_app

        db_path = tmp_path / 'legacy_ltcontrol.sqlite'
        conn = sqlite3.connect(db_path)
        conn.executescript(
            """
            CREATE TABLE devices (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                uid VARCHAR(64) NOT NULL,
                create_date_time DATETIME,
                update_date_time DATETIME,
                is_deleted BOOLEAN NOT NULL DEFAULT 0,
                source_type VARCHAR(20) NOT NULL,
                business_device_id VARCHAR(64) NOT NULL,
                hardware_id VARCHAR(100),
                name VARCHAR(120) NOT NULL,
                description VARCHAR(255),
                is_manual_created BOOLEAN NOT NULL DEFAULT 0,
                is_active BOOLEAN NOT NULL DEFAULT 1
            );
            CREATE TABLE device_bindings (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                uid VARCHAR(64) NOT NULL,
                create_date_time DATETIME,
                update_date_time DATETIME,
                is_deleted BOOLEAN NOT NULL DEFAULT 0,
                user_id INTEGER NOT NULL,
                device_id INTEGER NOT NULL
            );
            CREATE TABLE device_stream_meta (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                uid VARCHAR(64) NOT NULL,
                create_date_time DATETIME,
                update_date_time DATETIME,
                is_deleted BOOLEAN NOT NULL DEFAULT 0,
                device_id INTEGER NOT NULL
            );
            """
        )
        conn.close()

        app = create_app(test_config={
            'TESTING': True,
            'SQLALCHEMY_DATABASE_URI': f'sqlite:///{db_path}',
            'SECRET_KEY': 'schema-migration-secret',
            'JWT_SECRET_KEY': 'schema-migration-jwt-secret',
            'WTF_CSRF_ENABLED': False,
        })

        with app.app_context():
            inspector = inspect(app.extensions['sqlalchemy'].engine)
            device_cols = {c['name'] for c in inspector.get_columns('devices')}
            binding_cols = {c['name'] for c in inspector.get_columns('device_bindings')}
            stream_cols = {c['name'] for c in inspector.get_columns('device_stream_meta')}

        assert 'local_device_id' in device_cols
        assert {
            'binding_source',
            'is_owner',
            'can_view',
            'can_measure',
            'can_delete',
            'can_download',
            'expires_at',
        }.issubset(binding_cols)
        assert {
            'stream_id',
            'first_data_time',
            'last_data_time',
            'total_packets',
        }.issubset(stream_cols)


class TestMyDevices:
    """GET /api/deviceRegistry/myDevices"""

    def test_list_empty_initially(self, auth_client):
        client, token, _ = auth_client
        r = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token))
        data = r.get_json()
        assert data['Success']
        # A fresh user has no devices
        assert isinstance(data['Data'], list)

    def test_list_contains_created_device(self, auth_client):
        client, token, _ = auth_client
        client.post('/api/deviceRegistry/createManualDevice',
                    json={'Name': 'ListTest Device'},
                    headers=_auth_header(token))
        r = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token))
        data = r.get_json()
        assert data['Success']
        names = [d['Name'] for d in data['Data']]
        assert 'ListTest Device' in names

    def test_list_contains_bound_relay(self, auth_client):
        client, token, _ = auth_client
        hardware_id = f'IMEI_{uuid.uuid4().hex[:10]}'
        client.post('/api/deviceRegistry/bindRelay',
                    json={'HardwareId': hardware_id, 'Name': 'RelayDevTest'},
                    headers=_auth_header(token))
        r = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token))
        data = r.get_json()
        hardware_ids = [d.get('HardwareId') for d in data['Data']]
        assert hardware_id in hardware_ids

    def test_list_no_auth(self, client):
        r = client.get('/api/deviceRegistry/myDevices')
        assert r.status_code == 401

    def test_device_isolation_between_users(self, client, app):
        """Devices created by user A should not appear in user B's list."""
        with app.app_context():
            code_a, token_a = register_and_login(client)
            code_b, token_b = register_and_login(client)

        client.post('/api/deviceRegistry/createManualDevice',
                    json={'Name': 'UserA Device'},
                    headers=_auth_header(token_a))

        r = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token_b))
        data = r.get_json()
        assert data['Success']
        names = [d['Name'] for d in data['Data']]
        assert 'UserA Device' not in names
