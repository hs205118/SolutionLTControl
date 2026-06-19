"""Regression tests for native monitor board API endpoints."""

from tests.conftest import activate_device, build_frame, make_relay_body
from extensions import db
from models.device import Device


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _upsert_and_activate_local(client, token: str, hardware_id: str, name: str) -> dict:
    response = client.post(
        '/api/monitorBoard/upsertLocalRelay',
        json={'HardwareId': hardware_id, 'Name': name},
        headers=_auth_header(token),
    )
    data = response.get_json() or {}
    assert response.status_code == 200
    assert data.get('Success'), data
    activate_device(client, token, data['Data']['BusinessDeviceId'])
    return data['Data']


class TestMonitorBoardApi:
    def test_history_returns_json_with_chart_points(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-HIST-001'
        _upsert_and_activate_local(client, token, hardware_id, 'History Device')

        response = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'History Device',
                'ReportName': 'History Report',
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

    def test_unbind_clears_saved_sessions_before_rebind(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-UNBIND-SESSION-001'

        created = client.post(
            '/api/monitorBoard/upsertLocalRelay',
            json={'HardwareId': hardware_id, 'Name': 'Unbind Session Device'},
            headers=_auth_header(token),
        )
        created_data = created.get_json() or {}
        assert created.status_code == 200
        assert created_data.get('Success'), created_data
        device_id = created_data['Data']['DeviceId']
        business_device_id = created_data['Data']['BusinessDeviceId']
        activate_device(client, token, business_device_id)

        uploaded = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Unbind Session Device',
                'ReportName': 'Report Before Unbind',
                'Packets': [{'PayloadHex': build_frame().hex()}],
            },
            headers=_auth_header(token),
        )
        uploaded_data = uploaded.get_json() or {}
        assert uploaded.status_code == 200
        assert uploaded_data.get('Success'), uploaded_data

        before = client.get(
            f'/api/monitorBoard/reports/{device_id}',
            headers=_auth_header(token),
        )
        before_data = before.get_json() or {}
        assert before.status_code == 200
        assert before_data['Total'] == 1

        snapshot = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token)).get_json()
        device = next(item for item in snapshot['Data']['Devices'] if item['HardwareId'] == hardware_id)
        unbound = client.post(
            f"/api/monitorBoard/unbind/{device['BindingId']}",
            headers=_auth_header(token),
        )
        unbound_data = unbound.get_json() or {}
        assert unbound.status_code == 200
        assert unbound_data.get('Success'), unbound_data

        rebound = client.post(
            '/api/monitorBoard/upsertLocalRelay',
            json={'HardwareId': hardware_id, 'Name': 'Unbind Session Device'},
            headers=_auth_header(token),
        )
        rebound_data = rebound.get_json() or {}
        assert rebound.status_code == 200
        assert rebound_data.get('Success'), rebound_data
        assert rebound_data['Data']['DeviceId'] == device_id
        with client.application.app_context():
            assert db.session.get(Device, device_id).is_active is True

        after = client.get(
            f'/api/monitorBoard/reports/{device_id}',
            headers=_auth_header(token),
        )
        after_data = after.get_json() or {}
        assert after.status_code == 200
        assert after_data['Total'] == 0

    def test_history_supports_offset_limit_for_lazy_table(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-HIST-PAGED-001'
        _upsert_and_activate_local(client, token, hardware_id, 'Paged History Device')
        packets = [
            {'PayloadHex': build_frame(integer_value=100 + i).hex()}
            for i in range(75)
        ]

        response = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Paged History Device',
                'ReportName': 'Paged History Report',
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

    def test_local_upload_without_report_name_is_discarded(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-NO-REPORT-001'

        response = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'No Report Device',
                'Packets': [{'PayloadHex': build_frame().hex()}],
            },
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data
        assert data['Data']['Accepted'] == 0

    def test_report_list_and_detail_for_saved_local_measurement(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-REPORT-001'
        _upsert_and_activate_local(client, token, hardware_id, 'Report Device')

        response = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Report Device',
                'ReportName': 'Report A',
                'Packets': [{'PayloadHex': build_frame().hex()}],
            },
            headers=_auth_header(token),
        )
        assert response.status_code == 200

        snapshot = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token)).get_json()
        device = next(item for item in snapshot['Data']['Devices'] if item['HardwareId'] == hardware_id)

        reports = client.get(
            f"/api/monitorBoard/reports/{device['DeviceId']}",
            headers=_auth_header(token),
        )
        report_data = reports.get_json() or {}
        assert reports.status_code == 200
        assert len(report_data['Data']) == 1
        assert report_data['Data'][0]['ReportName'] == 'Report A'

        session_id = report_data['Data'][0]['SessionId']
        detail = client.get(
            f'/api/monitorBoard/report/{session_id}',
            headers=_auth_header(token),
        )
        detail_data = detail.get_json() or {}
        assert detail.status_code == 200
        assert detail_data['Total'] == 1

    def test_relay_measurement_requires_running_session(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-RELAY-SESSION-001'

        bind = client.post(
            '/api/monitorBoard/bindRelay',
            json={'HardwareId': hardware_id, 'Name': 'Relay Session Device'},
            headers=_auth_header(token),
        )
        assert bind.status_code == 200
        snapshot = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token)).get_json()
        device = next(item for item in snapshot['Data']['Devices'] if item['HardwareId'] == hardware_id)
        activate_device(client, token, device['BusinessDeviceId'])

        frame = build_frame(integer_value=321)
        discarded = client.post('/api/relayIngest/upload', json=make_relay_body(hardware_id, frame))
        assert discarded.status_code == 200
        assert discarded.get_json()['Success'] is True

        history = client.get(
            f"/api/monitorBoard/history/{device['DeviceId']}",
            headers=_auth_header(token),
        ).get_json()
        assert history['Total'] == 0

        started = client.post(
            '/api/monitorBoard/measurement/start',
            json={'DeviceId': device['DeviceId']},
            headers=_auth_header(token),
        )
        session_id = started.get_json()['Data']['SessionId']
        accepted = client.post('/api/relayIngest/upload', json=make_relay_body(hardware_id, build_frame(integer_value=322)))
        assert accepted.status_code == 200

        finished = client.post(
            '/api/monitorBoard/measurement/finish',
            json={'SessionId': session_id},
            headers=_auth_header(token),
        )
        assert finished.status_code == 200
        saved = client.post(
            '/api/monitorBoard/measurement/save',
            json={'SessionId': session_id, 'ReportName': 'Relay Report'},
            headers=_auth_header(token),
        )
        assert saved.status_code == 200

        detail = client.get(
            f'/api/monitorBoard/report/{session_id}',
            headers=_auth_header(token),
        ).get_json()
        assert detail['Total'] == 1
