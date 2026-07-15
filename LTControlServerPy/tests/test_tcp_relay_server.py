"""TCP 中转协议的 socket 级回归测试。"""

import socket
import threading
import uuid

from extensions import db
from gateway_ingest import tcp_server
from models.device import Device
from models.measurement import MonitorMeasurementSession
from storage.sqlite_session_store import get_session_data_store
from storage.session_management_cache import session_management_cache
from tests.conftest import activate_device, register_and_login


def _packet(imei: str) -> bytes:
    frame = bytes.fromhex('100801010002060307021e')
    return frame + imei.encode('ascii')


def _exchange(app, payload: bytes) -> bytes:
    server_sock, client_sock = socket.socketpair()
    client_sock.settimeout(2)
    tcp_server.tcp_server_state['active_connections'] += 1
    thread = threading.Thread(
        target=tcp_server.handle_client_connection,
        args=(server_sock, ('test-client', 5001), app),
        daemon=True,
    )
    thread.start()
    try:
        client_sock.sendall(payload)
        return client_sock.recv(2)
    finally:
        client_sock.close()
        thread.join(timeout=2)


def _send_successfully(app, payload: bytes) -> bytes:
    server_sock, client_sock = socket.socketpair()
    client_sock.settimeout(2)
    tcp_server.tcp_server_state['active_connections'] += 1
    thread = threading.Thread(
        target=tcp_server.handle_client_connection,
        args=(server_sock, ('test-client', 5001), app),
        daemon=True,
    )
    thread.start()
    try:
        client_sock.sendall(payload)
        client_sock.shutdown(socket.SHUT_WR)
        return client_sock.recv(2)
    finally:
        client_sock.close()
        thread.join(timeout=2)


def test_tcp_accept_loop_passes_expected_client_arguments(app, monkeypatch):
    handled = threading.Event()

    def fake_handle(conn, _addr, received_app):
        try:
            assert received_app is app
            handled.set()
        finally:
            conn.close()
            tcp_server.tcp_server_state['active_connections'] -= 1

    monkeypatch.setattr(tcp_server, 'handle_client_connection', fake_handle)
    tcp_server.start_tcp_relay_server(app, host='127.0.0.1', port=0)
    server_socket = tcp_server.tcp_server_state['server_socket']
    port = server_socket.getsockname()[1]

    try:
        with socket.create_connection(('127.0.0.1', port), timeout=2):
            assert handled.wait(timeout=2)
    finally:
        tcp_server.stop_tcp_relay_server()
        thread = tcp_server.tcp_server_state.get('server_thread')
        if thread:
            thread.join(timeout=2)
        tcp_server.tcp_server_state['active_connections'] = 0


def test_tcp_unknown_imei_returns_not_registered(app):
    imei = f'86{uuid.uuid4().int % 10**13:013d}'

    assert _exchange(app, _packet(imei)) == bytes.fromhex('aa01')


def test_tcp_registered_but_unbound_imei_returns_not_activated(app):
    imei = f'87{uuid.uuid4().int % 10**13:013d}'
    with app.app_context():
        device = Device(
            source_type='relay',
            business_device_id=f'tcp-test-{uuid.uuid4().hex}',
            hardware_id=imei,
            name='TCP unbound test device',
            is_manual_created=False,
            is_active=True,
        )
        db.session.add(device)
        db.session.commit()

    assert _exchange(app, _packet(imei)) == bytes.fromhex('aa02')


def test_tcp_activated_device_without_running_session_returns_not_measuring(client, app):
    imei = f'89{uuid.uuid4().int % 10**13:013d}'
    _, token = register_and_login(client)
    bind_response = client.post(
        '/api/deviceRegistry/bindRelay',
        json={'HardwareId': imei, 'Name': 'TCP activated test device'},
        headers={'Authorization': f'Bearer {token}'},
    )
    assert bind_response.status_code == 200
    business_device_id = bind_response.get_json()['Data']['BusinessDeviceId']
    activate_device(client, token, business_device_id)

    assert _exchange(app, _packet(imei)) == bytes.fromhex('aa03')


def test_tcp_running_session_commits_sqlite_before_reporting_success(client, app):
    imei = f'90{uuid.uuid4().int % 10**13:013d}'
    _, token = register_and_login(client)
    headers = {'Authorization': f'Bearer {token}'}
    bind_response = client.post(
        '/api/deviceRegistry/bindRelay',
        json={'HardwareId': imei, 'Name': 'TCP durable report device'},
        headers=headers,
    )
    device_data = bind_response.get_json()['Data']
    activate_device(client, token, device_data['BusinessDeviceId'])
    snapshot = client.get('/api/monitorBoard/snapshot', headers=headers).get_json()
    device_id = next(
        item['DeviceId'] for item in snapshot['Data']['Devices']
        if item['HardwareId'] == imei
    )
    started = client.post(
        '/api/monitorBoard/measurement/start',
        json={'DeviceId': device_id},
        headers=headers,
    )
    session_id = started.get_json()['Data']['SessionId']

    assert _send_successfully(app, _packet(imei)) == b''

    with app.app_context():
        session = db.session.get(MonitorMeasurementSession, session_id)
        # 高频 TCP 请求不再逐包写 MySQL；管理端累计数来自每会话 Redis 对象，
        # 测试结束时才从 SQLite 一次性校准关系库基础元数据。
        assert session.record_count == 0
        assert session_management_cache.get(session_id)['record_count'] == 1
        assert get_session_data_store().record_count(session_id) == 1
        assert get_session_data_store().get_stream_range(
            session_id, device_id
        ) == (1, 1)


def test_admin_started_tcp_measurement_can_finish_and_save(client, app):
    imei = f'91{uuid.uuid4().int % 10**13:013d}'
    _, token = register_and_login(client)
    headers = {'Authorization': f'Bearer {token}'}
    bound = client.post(
        '/api/deviceRegistry/bindRelay',
        json={'HardwareId': imei, 'Name': 'Admin TCP report device'},
        headers=headers,
    ).get_json()['Data']
    activate_device(client, token, bound['BusinessDeviceId'])
    snapshot = client.get('/api/monitorBoard/snapshot', headers=headers).get_json()
    device_id = next(
        item['DeviceId'] for item in snapshot['Data']['Devices']
        if item['HardwareId'] == imei
    )
    login = client.post(
        '/login',
        data={'login_name': 'admin', 'password': 'admin123'},
        follow_redirects=False,
    )
    assert login.status_code in (302, 303)
    started = client.post(
        '/api/admin/monitor_measurement/start', json={'DeviceId': device_id}
    )
    session_id = started.get_json()['data']['SessionId']

    assert _send_successfully(app, _packet(imei)) == b''
    finished = client.post(
        '/api/admin/monitor_measurement/finish', json={'SessionId': session_id}
    )
    assert finished.status_code == 200
    assert finished.get_json()['data']['Status'] == 'ended'
    saved = client.post(
        '/api/admin/monitor_measurement/save',
        json={'SessionId': session_id, 'ReportName': 'Admin TCP Report'},
    )
    assert saved.status_code == 200
    assert saved.get_json()['data']['RecordCount'] == 1


def test_tcp_processing_exception_returns_defined_error(app, monkeypatch):
    imei = f'88{uuid.uuid4().int % 10**13:013d}'

    def _raise_processing_error(packet, state):
        raise RuntimeError('simulated database failure')

    monkeypatch.setattr(tcp_server, '_process_valid_packet', _raise_processing_error)

    assert _exchange(app, _packet(imei)) == bytes.fromhex('aaff')
