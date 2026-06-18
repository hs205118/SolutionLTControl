# 修改时间：2026-05-26  修改原因：测量数据模块测试用例
"""
测试 /api/measurement/* 接口：
- 上传测量数据
- 查询数据（分页、时间范围过滤）
- CSV 导出
- 权限控制
"""
import uuid
from datetime import datetime, timezone, timedelta

import pytest
from tests.conftest import register_and_login, activate_device


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _create_device(client, token, name='Test Device') -> str:
    """Helper: create a manual device and return its BusinessDeviceId."""
    r = client.post('/api/deviceRegistry/createManualDevice',
                    json={'Name': name},
                    headers=_auth_header(token))
    data = r.get_json()
    assert data['Success'], f'create device failed: {data}'
    return data['Data']['BusinessDeviceId']


def _make_measurement(value: float = 1.23, device_code: int = 1, unit_code: int = 1,
                      measured_at: str = None) -> dict:
    if measured_at is None:
        measured_at = datetime.now(timezone.utc).isoformat()
    return {
        'DeviceCode': device_code,
        'UnitCode': unit_code,
        'Value': value,
        'ShowValue': str(value),
        'DecimalPlaces': 2,
        'MeasuredAt': measured_at,
        'RawPacketHex': '10080101000100020302' + '00',
    }


class TestMeasurementUpload:
    """POST /api/measurement/upload"""

    def test_upload_single_measurement(self, auth_client, app):
        client, token, _ = auth_client
        bid = _create_device(client, token)
        activate_device(client, token, bid)
        r = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [_make_measurement(1.23)],
        }, headers=_auth_header(token))
        data = r.get_json()
        assert data['Success'], data
        assert '1' in data.get('Message', '')

    def test_upload_multiple_measurements(self, auth_client, app):
        client, token, _ = auth_client
        bid = _create_device(client, token)
        activate_device(client, token, bid)
        measurements = [_make_measurement(float(i)) for i in range(10)]
        r = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': measurements,
        }, headers=_auth_header(token))
        data = r.get_json()
        assert data['Success'], data
        assert '10' in data.get('Message', '')

    def test_upload_missing_business_device_id(self, auth_client):
        client, token, _ = auth_client
        r = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': '',
            'Measurements': [_make_measurement()],
        }, headers=_auth_header(token))
        assert r.status_code in (200, 400)
        assert not r.get_json()['Success']

    def test_upload_empty_measurements_list(self, auth_client):
        client, token, _ = auth_client
        bid = _create_device(client, token)
        r = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [],
        }, headers=_auth_header(token))
        assert not r.get_json()['Success']

    def test_upload_too_many_measurements_rejected(self, auth_client):
        client, token, _ = auth_client
        bid = _create_device(client, token)
        measurements = [_make_measurement(float(i)) for i in range(1001)]
        r = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': measurements,
        }, headers=_auth_header(token))
        data = r.get_json() or {}
        assert r.status_code == 413
        assert data.get('Code') == 'BATCH_TOO_LARGE'

    def test_upload_no_access(self, client, app):
        """User B should not be able to upload to User A's device."""
        with app.app_context():
            _, token_a = register_and_login(client)
            _, token_b = register_and_login(client)
        bid = _create_device(client, token_a)
        r = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [_make_measurement()],
        }, headers=_auth_header(token_b))
        assert r.status_code == 403

    def test_upload_no_auth(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)
        bid = _create_device(client, token)
        r = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [_make_measurement()],
        })
        assert r.status_code == 401


class TestMeasurementStream:
    """GET /api/measurement/stream/<business_device_id>"""

    def test_query_returns_uploaded_data(self, auth_client, app):
        client, token, _ = auth_client
        bid = _create_device(client, token)
        activate_device(client, token, bid)
        # Upload 3 measurements
        measurements = [_make_measurement(float(i + 1)) for i in range(3)]
        client.post('/api/measurement/upload',
                    json={'BusinessDeviceId': bid, 'Measurements': measurements},
                    headers=_auth_header(token))
        r = client.get(f'/api/measurement/stream/{bid}',
                       headers=_auth_header(token))
        data = r.get_json()
        assert data['Success'], data
        rows = data['Data']
        assert len(rows) >= 3

    def test_query_pagination(self, auth_client, app):
        client, token, _ = auth_client
        bid = _create_device(client, token)
        activate_device(client, token, bid)
        measurements = [_make_measurement(float(i)) for i in range(20)]
        client.post('/api/measurement/upload',
                    json={'BusinessDeviceId': bid, 'Measurements': measurements},
                    headers=_auth_header(token))
        r = client.get(f'/api/measurement/stream/{bid}?limit=5&offset=0',
                       headers=_auth_header(token))
        data = r.get_json()
        assert data['Success']
        assert len(data['Data']) <= 5

    def test_query_time_range_filter(self, auth_client, app):
        client, token, _ = auth_client
        bid = _create_device(client, token)
        activate_device(client, token, bid)
        now = datetime.now(timezone.utc)
        old_time = (now - timedelta(hours=2)).isoformat()
        # One old measurement and one recent
        client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [_make_measurement(9.9, measured_at=old_time)],
        }, headers=_auth_header(token))
        client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [_make_measurement(1.1)],
        }, headers=_auth_header(token))
        # Query only recent data (last 30 minutes)
        from_ts = (now - timedelta(minutes=30)).strftime('%Y-%m-%dT%H:%M:%SZ')
        r = client.get(f'/api/measurement/stream/{bid}?from={from_ts}',
                       headers=_auth_header(token))
        data = r.get_json()
        assert data['Success']
        values = [row['Value'] for row in data['Data']]
        assert 1.1 in values
        assert 9.9 not in values

    def test_query_no_access(self, client, app):
        with app.app_context():
            _, token_a = register_and_login(client)
            _, token_b = register_and_login(client)
        bid = _create_device(client, token_a)
        r = client.get(f'/api/measurement/stream/{bid}',
                       headers=_auth_header(token_b))
        assert r.status_code == 403

    def test_query_nonexistent_device(self, auth_client):
        client, token, _ = auth_client
        r = client.get('/api/measurement/stream/non-existent-id-xyz',
                       headers=_auth_header(token))
        assert r.status_code == 403

    def test_query_no_auth(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)
        bid = _create_device(client, token)
        r = client.get(f'/api/measurement/stream/{bid}')
        assert r.status_code == 401


class TestMeasurementExport:
    """GET /api/measurement/stream/<bid>/export or similar export endpoint."""

    def test_csv_export_returns_data(self, auth_client, app):
        client, token, _ = auth_client
        bid = _create_device(client, token)
        activate_device(client, token, bid)
        measurements = [_make_measurement(float(i)) for i in range(5)]
        client.post('/api/measurement/upload',
                    json={'BusinessDeviceId': bid, 'Measurements': measurements},
                    headers=_auth_header(token))
        # Try the CSV export endpoint if it exists
        r = client.get(f'/api/measurement/stream/{bid}/export',
                       headers=_auth_header(token))
        if r.status_code == 404:
            pytest.skip('CSV export endpoint not implemented yet')
        assert r.status_code == 200
        # Should be CSV or JSON
        assert 'text/csv' in r.content_type or 'application/json' in r.content_type
