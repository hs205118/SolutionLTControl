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

    def test_history_supports_offset_limit_for_lazy_table(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-HIST-PAGED-001'
        packets = [
            {'PayloadHex': build_frame(integer_value=100 + i).hex()}
            for i in range(75)
        ]

        response = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Paged History Device',
                'Packets': packets,
            },
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data

        response = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token))
        snapshot = response.get_json() or {}
        device = next(
            item
            for item in snapshot['Data']['Devices']
            if item['HardwareId'] == hardware_id
        )

        first = client.get(
            f"/api/monitorBoard/history/{device['DeviceId']}?offset=0&limit=20",
            headers=_auth_header(token),
        )
        second = client.get(
            f"/api/monitorBoard/history/{device['DeviceId']}?offset=20&limit=50",
            headers=_auth_header(token),
        )
        first_data = first.get_json() or {}
        second_data = second.get_json() or {}
        assert first.status_code == 200
        assert second.status_code == 200
        assert first_data['Total'] == 75
        assert second_data['Total'] == 75
        assert len(first_data['Data']) == 20
        assert len(second_data['Data']) == 50
        first_values = {row['Value'] for row in first_data['Data']}
        second_values = {row['Value'] for row in second_data['Data']}
        assert first_values.isdisjoint(second_values)

    def test_api_http_exception_returns_json(self, client):
        response = client.get('/api/monitorBoard/notFoundForRegression')
        data = response.get_json() or {}
        assert response.status_code == 404
        assert response.is_json
        assert data.get('Success') is False
        assert data.get('Code') == 'Not Found'
