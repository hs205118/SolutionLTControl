# 修改时间：2026-05-26  修改原因：仪表盘模块测试用例
"""
测试 /api/dashboard/* 接口：
- 最新数据快照
- Dashboard HTML 页面
- 设备流概览
"""
import uuid
import pytest
from tests.conftest import (
    register_and_login, build_frame, make_relay_body,
    activate_device, start_measurement,
)
from api.dashboard import _build_user_stream_payload


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _admin_login(client):
    r = client.post('/login', data={'login_name': 'admin', 'password': 'admin123'}, follow_redirects=False)
    assert r.status_code in (302, 303), f'admin login failed, got {r.status_code}'


class TestDashboardLatest:
    """GET /api/dashboard/latest"""

    def test_latest_returns_summary(self, client):
        r = client.get('/api/dashboard/latest')
        assert r.status_code == 200
        data = r.get_json()
        assert data['Success']
        payload = data['Data']
        assert 'summary' in payload
        summary = payload['summary']
        assert 'deviceCount' in summary
        assert 'recordCount' in summary
        assert 'serverTime' in summary

    def test_latest_returns_rows(self, client, app):
        # Ingest some data first
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        _, token = register_and_login(client)
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'DashRelay'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)
        start_measurement(client, token, bid)
        frame = build_frame(integer_value=789, decimal_places=2)
        body = make_relay_body(hw_id, frame)
        client.post('/api/relayIngest/upload', json=body)

        r = client.get('/api/dashboard/latest?limit=5')
        data = r.get_json()
        assert data['Success']
        rows = data['Data']['rows']
        assert isinstance(rows, list)
        # At least one row should exist
        assert len(rows) >= 1

    def test_latest_hardware_id_present(self, client, app):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        _, token = register_and_login(client)
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'DashRelay2'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)
        start_measurement(client, token, bid)
        frame = build_frame()
        body = make_relay_body(hw_id, frame)
        client.post('/api/relayIngest/upload', json=body)

        r = client.get('/api/dashboard/latest?limit=50')
        data = r.get_json()
        hw_ids = [row['hardwareId'] for row in data['Data']['rows']]
        assert hw_id in hw_ids


class TestDashboardBoard:
    """GET /api/dashboard/board  – returns HTML page"""

    def test_board_returns_html(self, client):
        r = client.get('/api/dashboard/board')
        assert r.status_code == 200
        assert 'text/html' in r.content_type
        body = r.data.decode('utf-8')
        assert 'MeterHelper' in body or 'Dashboard' in body

    def test_board_custom_title(self, client):
        r = client.get('/api/dashboard/board?title=My+Custom+Board')
        assert r.status_code == 200
        body = r.data.decode('utf-8')
        assert 'My Custom Board' in body

    def test_board_contains_sse_script(self, client):
        r = client.get('/api/dashboard/board')
        body = r.data.decode('utf-8')
        assert 'EventSource' in body


class TestDashboardMobile:
    """GET /api/dashboard/mobile – mobile shell HTML page"""

    def test_mobile_requires_token_but_returns_html_shell(self, client):
        r = client.get('/api/dashboard/mobile')
        assert r.status_code == 200
        assert 'text/html' in r.content_type
        body = r.data.decode('utf-8')
        assert 'viewport' in body

    def test_mobile_with_valid_token_contains_responsive_layout(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        r = client.get(f'/api/dashboard/mobile?token={token}')
        assert r.status_code == 200
        assert 'text/html' in r.content_type
        body = r.data.decode('utf-8')
        assert 'viewport-fit=cover' in body
        assert 'EventSource' in body
        assert 'min-height: 44px' in body


class TestDashboardUserCenter:
    """GET /api/dashboard/user-center – host bridge into website membership center"""

    def test_user_center_redirects_to_login_when_missing_token(self, client):
        r = client.get('/api/dashboard/user-center', follow_redirects=False)
        assert r.status_code in (301, 302)
        assert '/api/dashboard/login' in r.headers['Location']

    def test_user_center_with_valid_token_reaches_membership_center(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        r = client.get(f'/api/dashboard/user-center?token={token}', follow_redirects=True)
        assert r.status_code == 200
        assert 'text/html' in r.content_type


class TestDashboardWpfPage:
    """GET /api/dashboard/wpf – embedded host shell"""

    def test_wpf_without_token_returns_login_prompt_html(self, client):
        r = client.get('/api/dashboard/wpf')
        assert r.status_code == 200
        assert 'text/html' in r.content_type
        body = r.data.decode('utf-8')
        assert 'Please log in first' in body

    def test_wpf_with_valid_token_redirects_to_monitor_board(self, client, app):
        # 修改时间：2026-06-01  修改原因：验证 WPF token 桥接入口会复用数据看板页面
        with app.app_context():
            _, token = register_and_login(client)

        r = client.get(f'/api/dashboard/wpf?token={token}', follow_redirects=False)
        assert r.status_code in (301, 302)
        assert '/monitor_board?embed=1' in r.headers['Location']


class TestMonitorBoardRefresh:
    """Admin monitor board 3-second refresh shell."""

    def test_monitor_board_contains_3_second_countdown(self, client):
        _admin_login(client)
        r = client.get('/monitor_board')
        assert r.status_code == 200
        body = r.data.decode('utf-8')
        assert '3秒刷新' in body
        assert '绑定新设备' in body
        assert '共享选中设备' in body
        assert 'device_share_batch' in body
        assert 'const POLL_SECS = 3' in body
        assert 'setInterval(tickCountdown, 100)' in body

    def test_monitor_snapshot_returns_payload(self, client):
        _admin_login(client)
        r = client.get('/api/admin/monitor_snapshot')
        assert r.status_code == 200
        data = r.get_json()
        assert data['flag']
        assert 'devices' in data['data']
        assert 'serverTime' in data['data']


class TestAdminMenuSettings:
    """Admin sidebar and settings pages."""

    def test_activation_settings_moved_to_membership_config(self, client):
        _admin_login(client)

        r = client.get('/membership/config-settings')
        assert r.status_code == 200
        body = r.data.decode('utf-8')
        assert '配置设置' in body
        assert '设备激活设置' in body
        assert '/membership/config-settings' in body
        assert '/api/admin/membership/config-settings/activation' in body

        r = client.get('/system_settings')
        assert r.status_code == 200
        body = r.data.decode('utf-8')
        assert 'SMTP邮箱服务器配置' in body
        assert 'API 文档安全开关' in body
        assert '设备激活设置' not in body

    def test_admin_can_toggle_api_docs_immediately(self, client):
        _admin_login(client)
        disabled = client.post(
            '/api/admin/system_settings/api_docs', json={'enabled': False}
        )
        assert disabled.get_json()['flag'] is True
        assert client.get('/swagger').status_code == 404

        enabled = client.post(
            '/api/admin/system_settings/api_docs', json={'enabled': True}
        )
        assert enabled.get_json()['flag'] is True
        assert client.get('/swagger').status_code == 200


class TestDashboardStreams:
    """GET /api/dashboard/streams  – requires auth"""

    def test_streams_requires_auth(self, client):
        r = client.get('/api/dashboard/streams')
        assert r.status_code == 401

    def test_streams_returns_device_list(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)
        client.post('/api/deviceRegistry/createManualDevice',
                    json={'Name': 'DashStreamTest'},
                    headers=_auth_header(token))
        r = client.get('/api/dashboard/streams', headers=_auth_header(token))
        data = r.get_json()
        assert data['Success']
        items = data['Data']
        names = [i['Name'] for i in items]
        assert 'DashStreamTest' in names


class TestDashboardUserStream:
    """GET /api/dashboard/userstream"""

    def test_userstream_returns_direct_measurement_latest_value(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)
        r_dev = client.post('/api/deviceRegistry/createManualDevice',
                            json={'Name': 'WPF Direct Stream'},
                            headers=_auth_header(token))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)

        r_upload = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [{
                'DeviceCode': 1,
                'UnitCode': 1,
                'Value': 45.67,
                'ShowValue': '45.67',
                'DecimalPlaces': 2,
            }],
        }, headers=_auth_header(token))
        assert r_upload.get_json()['Success']

        user_id = int(client.get('/api/auth/authToken', headers=_auth_header(token)).get_json()['UserId'])
        payload = _build_user_stream_payload(user_id)
        devices = payload['devices']
        direct = next(d for d in devices if d['businessDeviceId'] == bid)
        assert direct['showValue'] == '45.67'
        assert direct['totalPackets'] >= 1


class TestDashboardDevicesPage:
    """GET /api/dashboard/devices – HTML page"""

    def test_devices_page_returns_html(self, client):
        r = client.get('/api/dashboard/devices')
        assert r.status_code == 200
        assert 'text/html' in r.content_type


class TestDashboardDeviceDetailPage:
    """GET /api/dashboard/device/<bid>"""

    def test_device_detail_page(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)
        r_dev = client.post('/api/deviceRegistry/createManualDevice',
                             json={'Name': 'DetailTest'},
                             headers=_auth_header(token))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']
        r = client.get(f'/api/dashboard/device/{bid}')
        assert r.status_code == 200
        assert 'text/html' in r.content_type
