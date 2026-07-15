from datetime import datetime, timedelta, timezone

from extensions import db
from models.device import Device, DeviceBinding
from models.measurement import MonitorMeasurementSession
from models.user import User
from storage.session_management_cache import session_management_cache
from tests.conftest import register_and_login


def _login_admin(client):
    response = client.post(
        '/login',
        data={'login_name': 'admin', 'password': 'admin123'},
        follow_redirects=False,
    )
    assert response.status_code == 302


def _create_running_session(user, suffix: str, minutes_ago: int):
    device = Device(
        source_type='relay',
        business_device_id=f'connected-{suffix}',
        hardware_id=f'8600000000{suffix[-5:]}',
        name=f'Connected Device {suffix}',
        is_active=True,
    )
    db.session.add(device)
    db.session.flush()
    db.session.add(DeviceBinding(
        user_id=user.id,
        device_id=device.id,
        binding_source='relay',
        is_owner=True,
        can_view=True,
        can_measure=True,
    ))
    measurement = MonitorMeasurementSession(
        device_id=device.id,
        user_id=user.id,
        source_type='relay',
        status='running',
        started_at=datetime.now(timezone.utc).replace(tzinfo=None) - timedelta(minutes=minutes_ago),
    )
    db.session.add(measurement)
    db.session.commit()
    return device, measurement


def test_connected_devices_is_admin_only(client, app):
    user_code, _token = register_and_login(client, pwd='TestPass1234!')
    response = client.post(
        '/login',
        data={'login_name': user_code, 'password': 'TestPass1234!'},
        follow_redirects=False,
    )
    assert response.status_code == 302

    page = client.get('/connected_devices', follow_redirects=False)
    api = client.get('/api/admin/connected_devices')
    assert page.status_code == 302
    assert api.status_code == 403


def test_connected_devices_menu_is_visible_after_admin_login(client):
    _login_admin(client)

    page = client.get('/admin')
    html = page.get_data(as_text=True)

    assert page.status_code == 200
    assert 'data-bs-target="#nav-userdata" aria-expanded="true"' in html
    assert 'class="collapse nav-group-content show" id="nav-userdata"' in html
    assert 'href="/connected_devices"' in html


def test_connected_devices_lists_filters_and_sorts_running_tests(client, app):
    owner_code, _token = register_and_login(client)
    other_code, _other_token = register_and_login(client)
    with app.app_context():
        owner = User.query.filter_by(login_name=owner_code, is_deleted=False).first()
        other = User.query.filter_by(login_name=other_code, is_deleted=False).first()
        _device_a, session_a = _create_running_session(owner, '10001', 30)
        _device_b, session_b = _create_running_session(other, '10002', 10)

        session_management_cache.initialize(session_a.id)
        session_management_cache.increment(session_a.id, 7)
        session_management_cache.record_outcome(
            session_a.id,
            received=12,
            rejected=2,
            failed=1,
            abnormal=2,
        )
        session_management_cache.initialize(session_b.id)
        session_management_cache.increment(session_b.id, 20)
        session_management_cache.record_outcome(session_b.id, received=20)
        owner_id = owner.id

    _login_admin(client)
    page = client.get('/connected_devices')
    assert page.status_code == 200
    assert '连接设备' in page.get_data(as_text=True)

    filtered = client.get(
        f'/api/admin/connected_devices?user_id={owner_id}&sort_by=packet_count&sort_order=desc'
    )
    payload = filtered.get_json()
    assert filtered.status_code == 200
    assert payload['flag'] is True
    assert payload['total'] == 1
    row = payload['data'][0]
    assert row['userCode'] == owner_code
    assert row['receivedCount'] == 12
    assert row['acceptedCount'] == 7
    assert row['rejectedCount'] == 2
    assert row['failedCount'] == 1
    assert row['abnormalCount'] == 2

    sorted_response = client.get(
        '/api/admin/connected_devices?sort_by=duration&sort_order=desc&per_page=100'
    )
    rows = sorted_response.get_json()['data']
    relevant = [row for row in rows if row['userCode'] in (owner_code, other_code)]
    assert [row['userCode'] for row in relevant] == [owner_code, other_code]
