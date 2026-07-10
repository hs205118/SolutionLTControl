# 修改时间：2026-05-26  修改原因：端到端全流程测试用例
"""
端到端 (E2E) 全流程测试：
模拟真实业务场景，从注册用户到查看数据的完整链路。
"""
import uuid
from datetime import datetime, timezone

import pytest
from tests.conftest import (
    register_and_login, build_frame, make_relay_body,
    make_user_code, activate_device, start_measurement, save_measurement
)


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


class TestE2ERelayFlow:
    """
    完整中转设备流程：
    注册 → 绑定中转设备 → 中转上报数据 → 查询数据 → 看板确认
    """

    def test_full_relay_ingestion_and_query(self, client, app):
        # Step 1: Register and login
        with app.app_context():
            user_code, token = register_and_login(client)

        # Step 2: Bind relay device
        hw_id = f'IMEI_{uuid.uuid4().hex[:12]}'
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'E2E Relay'},
                             headers=_auth_header(token))
        assert r_bind.get_json()['Success'], r_bind.get_json()
        bid = r_bind.get_json()['Data']['BusinessDeviceId']

        # Step 2.5: activate this concrete device (no activation => no sync)
        activate_device(client, token, bid)
        session = start_measurement(client, token, bid)

        # Step 3: Relay ingests 5 packets with known values
        ingested_values = [123, 456, 789, 100, 250]  # integer_value with 2 decimal places
        for iv in ingested_values:
            frame = build_frame(device_code=0x01, unit_code=0x01,
                                integer_value=iv, decimal_places=2)
            body = make_relay_body(hw_id, frame)
            r = client.post('/api/relayIngest/upload', json=body)
            assert r.get_json()['Success'], f'ingest failed for value {iv}: {r.get_json()}'

        # 修改时间：2026-07-10  修改原因：运行中数据按设计仅位于 Redis，
        # 保存后再验证测量流与设备统计，完整覆盖真实用户操作链路。
        save_measurement(client, token, session['Data']['SessionId'], 'E2E Relay Report')

        # Step 4: Owner queries measurement data
        r_data = client.get(f'/api/measurement/stream/{bid}',
                            headers=_auth_header(token))
        data = r_data.get_json()
        assert data['Success'], data
        stored_values = sorted([row['Value'] for row in data['Data']])
        expected_values = sorted([iv / 100.0 for iv in ingested_values])
        assert stored_values == expected_values, (
            f'Expected {expected_values}, got {stored_values}'
        )

        # Step 5: Dashboard latest should contain this hardware ID
        r_latest = client.get('/api/dashboard/latest?limit=100')
        latest_data = r_latest.get_json()
        assert latest_data['Success']
        hw_ids = [row['hardwareId'] for row in latest_data['Data']['rows']]
        assert hw_id in hw_ids, f'{hw_id} not found in dashboard rows'

        # Step 6: Device list should show this device with packet count > 0
        r_devices = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token))
        devices = r_devices.get_json()['Data']
        device = next((d for d in devices if d['BusinessDeviceId'] == bid), None)
        assert device is not None, 'Bound device not found in myDevices'
        assert device['TotalPackets'] >= 5, f'Expected >=5 packets, got {device["TotalPackets"]}'


class TestE2EManualDeviceFlow:
    """
    手动设备直连流程：
    注册 → 创建手动设备 → 上传测量数据 → 查询数据
    """

    def test_manual_device_full_flow(self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)

        # Create manual device
        r_dev = client.post('/api/deviceRegistry/createManualDevice',
                             json={'Name': 'PC Direct Connect', 'Description': 'WPF direct measurement'},
                             headers=_auth_header(token))
        assert r_dev.get_json()['Success']
        bid = r_dev.get_json()['Data']['BusinessDeviceId']
        assert bid.startswith('manual-')
        activate_device(client, token, bid)

        # Upload measurements directly (simulates WPF or mobile)
        measurements = [
            {
                'DeviceCode': 1,
                'UnitCode': 1,
                'Value': v,
                'ShowValue': str(v),
                'DecimalPlaces': 2,
                'MeasuredAt': datetime.now(timezone.utc).isoformat(),
            }
            for v in [1.11, 2.22, 3.33, 4.44, 5.55]
        ]
        r_upload = client.post('/api/measurement/upload',
                               json={'BusinessDeviceId': bid, 'Measurements': measurements},
                               headers=_auth_header(token))
        assert r_upload.get_json()['Success'], r_upload.get_json()

        # Query data back
        r_query = client.get(f'/api/measurement/stream/{bid}',
                             headers=_auth_header(token))
        data = r_query.get_json()
        assert data['Success']
        values = sorted([row['Value'] for row in data['Data']])
        assert values == [1.11, 2.22, 3.33, 4.44, 5.55]


class TestE2EDeviceSharingFlow:
    """
    设备共享流程：
    用户A创建设备 → 授权用户B查看 → 用户B可以查看数据 → 未授权用户C不能查看
    """

    def test_device_sharing(self, client, app):
        with app.app_context():
            _, token_a = register_and_login(client)
            _, token_b = register_and_login(client)
            _, token_c = register_and_login(client)

        # Get user B and C IDs
        uid_b = client.get('/api/auth/authToken',
                           headers=_auth_header(token_b)).get_json()['UserId']

        # User A creates device and uploads data
        r_dev = client.post('/api/deviceRegistry/createManualDevice',
                             json={'Name': 'Shared Device'},
                             headers=_auth_header(token_a))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token_a, bid)
        client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [{'DeviceCode': 1, 'UnitCode': 1, 'Value': 9.9,
                               'ShowValue': '9.9', 'DecimalPlaces': 1,
                               'MeasuredAt': datetime.now(timezone.utc).isoformat()}],
        }, headers=_auth_header(token_a))

        # User B cannot access yet
        r_pre = client.get(f'/api/measurement/stream/{bid}', headers=_auth_header(token_b))
        assert r_pre.status_code == 403

        # User A grants access to User B
        r_grant = client.post('/api/entitlement/grantDeviceAccess', json={
            'BusinessDeviceId': bid,
            'TargetUserId': uid_b,
            'CanView': True,
            'CanMeasure': False,
            'CanDelete': False,
            'CanDownload': True,
        }, headers=_auth_header(token_a))
        assert r_grant.get_json()['Success']

        # User B can now access
        r_post = client.get(f'/api/measurement/stream/{bid}', headers=_auth_header(token_b))
        assert r_post.get_json()['Success']
        values = [row['Value'] for row in r_post.get_json()['Data']]
        assert 9.9 in values

        # User C still cannot access
        r_c = client.get(f'/api/measurement/stream/{bid}', headers=_auth_header(token_c))
        assert r_c.status_code == 403


class TestE2EDeviceReinstall:
    """
    重装同步流程：
    用户A创建设备并上传数据 → 模拟重装（重新登录）→ 查询设备列表仍可见
    """

    def test_device_survives_relogin(self, client, app):
        code = make_user_code()
        with app.app_context():
            _, token1 = register_and_login(client, user_code=code)

        r_dev = client.post('/api/deviceRegistry/createManualDevice',
                             json={'Name': 'Reinstall Device'},
                             headers=_auth_header(token1))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token1, bid)

        # Simulate upload
        client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [{'DeviceCode': 1, 'UnitCode': 1, 'Value': 42.0,
                               'ShowValue': '42', 'DecimalPlaces': 0,
                               'MeasuredAt': datetime.now(timezone.utc).isoformat()}],
        }, headers=_auth_header(token1))

        # "Reinstall" — get a fresh token
        r_relogin = client.post('/api/auth/login', json={'UserCode': code, 'UserPwd': 'TestPass1234!'})
        token2 = r_relogin.get_json()['Token']

        # Device list still shows the device
        r_devices = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token2))
        bids = [d['BusinessDeviceId'] for d in r_devices.get_json()['Data']]
        assert bid in bids, 'Device must survive relogin (reinstall scenario)'

        # Data is still accessible
        r_data = client.get(f'/api/measurement/stream/{bid}', headers=_auth_header(token2))
        data = r_data.get_json()
        assert data['Success']
        values = [row['Value'] for row in data['Data']]
        assert 42.0 in values
