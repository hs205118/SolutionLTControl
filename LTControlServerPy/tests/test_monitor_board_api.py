"""Regression tests for native monitor board API endpoints."""

from tests.conftest import build_frame


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


class TestMonitorBoardApi:
    def test_history_returns_json_with_chart_points(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-HIST-001'

        response = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'History Device',
                'Packets': [{'PayloadHex': build_frame().hex()}],
            },
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data

        response = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token))
        snapshot = response.get_json() or {}
        assert response.status_code == 200
        assert snapshot.get('Success'), snapshot
        device = next(
            item
            for item in snapshot['Data']['Devices']
            if item['HardwareId'] == hardware_id
        )

        response = client.get(
            f"/api/monitorBoard/history/{device['DeviceId']}",
            headers=_auth_header(token),
        )
        history = response.get_json() or {}
        assert response.status_code == 200
        assert response.is_json
        assert history.get('Success'), history
        assert len(history['Data']) == 1
        assert len(history['ChartPoints']) == 1
        assert history['Data'][0]['ShowValue']

    def test_history_empty_returns_json_not_html(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-HIST-EMPTY-001'

        response = client.post(
            '/api/monitorBoard/upsertLocalRelay',
            json={'HardwareId': hardware_id, 'Name': 'Empty History Device'},
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data
        device_id = data['Data']['DeviceId']

        response = client.get(
            f'/api/monitorBoard/history/{device_id}',
            headers=_auth_header(token),
        )
        history = response.get_json() or {}
        assert response.status_code == 200
        assert response.is_json
        assert history.get('Success'), history
        assert history['Data'] == []
        assert history['ChartPoints'] == []

    def test_api_http_exception_returns_json(self, client):
        response = client.get('/api/monitorBoard/notFoundForRegression')
        data = response.get_json() or {}
        assert response.status_code == 404
        assert response.is_json
        assert data.get('Success') is False
        assert data.get('Code') == 'Not Found'
