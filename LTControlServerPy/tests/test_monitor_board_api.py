"""Regression tests for native monitor board API endpoints."""

from datetime import datetime, timedelta, timezone

from tests.conftest import activate_device, build_frame, make_relay_body
import dashboard.live_cache as live_cache
from dashboard.realtime import get_user_revision
from extensions import db
from models.device import Device, DeviceBinding
from models.membership import DeviceMembership, MembershipRecord
from models.measurement import MeasurementReport, MonitorMeasurementSession
from storage.sqlite_session_store import get_session_data_store
from storage.session_management_cache import session_management_cache
from models.user import User


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _admin_login(client) -> None:
    response = client.post(
        '/login',
        data={'login_name': 'admin', 'password': 'admin123'},
        follow_redirects=False,
    )
    assert response.status_code in (302, 303)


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


class _FakeRedisClient:
    def __init__(self):
        self.store = {}
        self.ttls = {}

    def get(self, key):
        return self.store.get(key)

    def setex(self, key, ttl, value):
        self.store[key] = value
        self.ttls[key] = ttl

    def delete(self, key):
        self.store.pop(key, None)
        self.ttls.pop(key, None)


class TestMonitorBoardApi:
    def test_active_history_reads_complete_sqlite_not_short_live_window(
        self, auth_client
    ):
        """活动会话历史不得被 Redis 最近窗口截断。"""
        client, token, _ = auth_client
        hardware_id = 'MB-LIVE-FULL-HISTORY-001'
        created = _upsert_and_activate_local(
            client, token, hardware_id, 'Live Full History Device'
        )
        device_id = created['DeviceId']
        frame_one = build_frame(integer_value=101).hex()
        frame_two = build_frame(integer_value=202).hex()
        response = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Live Full History Device',
                'ReportId': 'live-full-history-report',
                'ReportName': 'Live Full History',
                'Status': 'running',
                'Packets': [
                    {'PayloadHex': frame_one},
                    {'PayloadHex': frame_two},
                ],
            },
            headers=_auth_header(token),
        )
        assert response.status_code == 200

        with client.application.app_context():
            payload = live_cache.get_live_session(device_id)
            assert payload is not None
            assert get_session_data_store().record_count(
                response.get_json()['Data']['SessionId']
            ) == 2
            # 修改时间：2026-07-15  修改原因：模拟第一条已超出 60 秒
            # Redis 窗口，验证历史接口仍从正式 SQLite 返回整次会话。
            payload['Packets'] = payload['Packets'][-1:]
            live_cache._save(device_id, payload)

        history = client.get(
            f'/api/monitorBoard/history/{device_id}?limit=20',
            headers=_auth_header(token),
        ).get_json()
        assert history['IsLive'] is True
        assert history['Storage'] == 'sqlite'
        assert history['Total'] == 2
        assert len(history['Data']) == 2
        assert [row['Value'] for row in history['ChartPoints']] == [1.01, 2.02]

    def test_admin_remote_measurement_creates_sqlite_and_saves_by_durable_count(
        self, auth_client
    ):
        client, token, _ = auth_client
        hardware_id = 'MB-ADMIN-RELAY-SQLITE-001'
        bind = client.post(
            '/api/monitorBoard/bindRelay',
            json={'HardwareId': hardware_id, 'Name': 'Admin Relay SQLite'},
            headers=_auth_header(token),
        )
        assert bind.status_code == 200
        snapshot = client.get(
            '/api/monitorBoard/snapshot', headers=_auth_header(token)
        ).get_json()
        device = next(
            item for item in snapshot['Data']['Devices']
            if item['HardwareId'] == hardware_id
        )
        activate_device(client, token, device['BusinessDeviceId'])

        _admin_login(client)
        started = client.post(
            '/api/admin/monitor_measurement/start',
            json={'DeviceId': device['DeviceId']},
        )
        started_data = started.get_json() or {}
        assert started.status_code == 200
        assert started_data.get('flag') is True
        session_id = started_data['data']['SessionId']
        with client.application.app_context():
            assert get_session_data_store().active_path(session_id).is_file()

        accepted = client.post(
            '/api/relayIngest/upload',
            json=make_relay_body(hardware_id, build_frame(integer_value=654)),
        )
        assert accepted.status_code == 200
        assert accepted.get_json()['Message'] == 'cached'

        with client.application.app_context():
            session = db.session.get(MonitorMeasurementSession, session_id)
            assert get_session_data_store().record_count(session_id) == 1
            assert session.record_count == 0
            assert session_management_cache.get(session_id)['record_count'] == 1

        cumulative_snapshot = client.get(
            '/api/monitorBoard/snapshot', headers=_auth_header(token)
        ).get_json()
        cumulative_device = next(
            item for item in cumulative_snapshot['Data']['Devices']
            if item['HardwareId'] == hardware_id
        )
        assert cumulative_device['PacketCount'] == 1
        assert cumulative_device['ActiveMeasurement']['RecordCount'] == 1
        active_measurement = client.get(
            f"/api/monitorBoard/measurement/active/{device['DeviceId']}",
            headers=_auth_header(token),
        ).get_json()['Data']
        assert active_measurement['PacketCount'] == 1

        live_detail = client.get(
            f'/api/monitorBoard/measurement/detail/{session_id}',
            headers=_auth_header(token),
        ).get_json()
        assert live_detail['PacketCount'] == 1
        assert live_detail['WindowPacketCount'] == 1

        finished = client.post(
            '/api/admin/monitor_measurement/finish', json={'SessionId': session_id}
        )
        assert finished.status_code == 200
        assert finished.get_json()['data']['Status'] == 'ended'
        saved = client.post(
            '/api/admin/monitor_measurement/save',
            json={'SessionId': session_id, 'ReportName': 'Admin Relay Report'},
        )
        saved_data = saved.get_json() or {}
        assert saved.status_code == 200
        assert saved_data.get('flag') is True
        assert saved_data['data']['RecordCount'] == 1

    def test_local_collection_commits_sqlite_before_cache_and_seals(self, auth_client, monkeypatch):
        client, token, _ = auth_client
        fake_redis = _FakeRedisClient()
        redis_url = 'redis://pytest-redis/0'

        class RedisFactory:
            @staticmethod
            def from_url(url, decode_responses=True):
                assert url == redis_url
                assert decode_responses is True
                return fake_redis

        class FakeRedisModule:
            Redis = RedisFactory

        monkeypatch.setattr(live_cache, 'redis', FakeRedisModule)
        monkeypatch.setattr(live_cache, '_redis_client', None)
        monkeypatch.setitem(client.application.config, 'REDIS_URL', redis_url)
        monkeypatch.setitem(client.application.config, 'MONITOR_LIVE_CACHE_TTL_SECONDS', 60)

        hardware_id = 'MB-LOCAL-REDIS-PATH-001'
        created = _upsert_and_activate_local(client, token, hardware_id, 'Redis Path Device')
        device_id = created['DeviceId']
        cache_key = f'ltcontrol:monitor:live:{device_id}'

        running = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Redis Path Device',
                'ReportId': 'redis-discard-report',
                'ReportName': 'Redis Draft To Discard',
                'Status': 'running',
                'Packets': [{'PayloadHex': build_frame(integer_value=111).hex()}],
            },
            headers=_auth_header(token),
        )
        running_data = running.get_json() or {}
        assert running.status_code == 200
        assert running_data.get('Success'), running_data
        assert fake_redis.get(cache_key) is not None

        snapshot = client.get(
            '/api/monitorBoard/snapshot',
            headers=_auth_header(token),
        )
        snapshot_data = snapshot.get_json() or {}
        assert snapshot.status_code == 200
        live_device = next(
            item
            for item in snapshot_data['Data']['Devices']
            if item['DeviceId'] == device_id
        )
        assert live_device['IsOnline'] is True
        assert live_device['ShowValue']
        assert live_device['TotalPackets'] == 1
        assert live_device['ActiveMeasurement']['IsLive'] is True

        history = client.get(
            f'/api/monitorBoard/history/{device_id}',
            headers=_auth_header(token),
        )
        history_data = history.get_json() or {}
        assert history.status_code == 200
        assert history_data['IsLive'] is True
        assert history_data['Total'] == 1
        assert len(history_data['ChartPoints']) == 1

        _admin_login(client)
        admin_snapshot = client.get('/api/admin/monitor_snapshot')
        admin_snapshot_data = admin_snapshot.get_json() or {}
        assert admin_snapshot.status_code == 200
        admin_device = next(
            item
            for item in admin_snapshot_data['data']['devices']
            if item['deviceId'] == device_id
        )
        assert admin_device['isOnline'] is True
        assert admin_device['showValue']
        assert admin_device['totalPackets'] == 1
        assert admin_device['activeMeasurement']['IsLive'] is True

        admin_history = client.get(f'/api/admin/device_history/{device_id}')
        admin_history_data = admin_history.get_json() or {}
        assert admin_history.status_code == 200
        assert admin_history_data['isLive'] is True
        assert admin_history_data['total'] == 1
        assert len(admin_history_data['chartPoints']) == 1

        discarded = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Redis Path Device',
                'ReportId': 'redis-discard-report',
                'ReportName': 'Redis Draft To Discard',
                'Status': 'discarded',
                'Packets': [],
            },
            headers=_auth_header(token),
        )
        discarded_data = discarded.get_json() or {}
        assert discarded.status_code == 200
        assert discarded_data.get('Success'), discarded_data
        assert fake_redis.get(cache_key) is None

        saved_running = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Redis Path Device',
                'ReportId': 'redis-save-report',
                'ReportName': 'Redis Draft To Save',
                'Status': 'running',
                'Packets': [{'PayloadHex': build_frame(integer_value=222).hex()}],
            },
            headers=_auth_header(token),
        )
        saved_running_data = saved_running.get_json() or {}
        assert saved_running.status_code == 200
        assert saved_running_data.get('Success'), saved_running_data
        assert fake_redis.get(cache_key) is not None

        saved = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Redis Path Device',
                'ReportId': 'redis-save-report',
                'ReportName': 'Redis Saved Report',
                'Status': 'saved',
                'Packets': [],
            },
            headers=_auth_header(token),
        )
        saved_data = saved.get_json() or {}
        assert saved.status_code == 200
        assert saved_data.get('Success'), saved_data
        assert fake_redis.get(cache_key) is None

        reports = client.get(
            f'/api/monitorBoard/reports/{device_id}',
            headers=_auth_header(token),
        ).get_json()
        assert reports['Total'] == 1
        assert reports['Data'][0]['ReportName'] == 'Redis Saved Report'
        with client.application.app_context():
            session = MonitorMeasurementSession.query.filter_by(
                device_id=device_id, status='saved', is_deleted=False
            ).one()
            report = MeasurementReport.query.filter_by(
                session_id=session.id, status='READY', is_deleted=False
            ).one()
            assert report.record_count == 1
            assert get_session_data_store().get_stream_range(session.id, device_id) == (1, 1)

    def test_upsert_local_device_does_not_activate_device(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-UPsert-NOT-ACTIVE-001'

        response = client.post(
            '/api/monitorBoard/upsertLocalRelay',
            json={'HardwareId': hardware_id, 'Name': 'Not Active Device'},
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data
        assert data['Data']['Activation']['IsActive'] is False

        snapshot = client.get(
            '/api/monitorBoard/snapshot',
            headers=_auth_header(token),
        )
        snapshot_data = snapshot.get_json() or {}
        device = next(
            item
            for item in snapshot_data['Data']['Devices']
            if item['HardwareId'] == hardware_id
        )
        assert device['Activation']['IsActive'] is False

        upload = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Not Active Device',
                'ReportName': 'Should Not Upload',
                'Packets': [{'PayloadHex': build_frame().hex()}],
            },
            headers=_auth_header(token),
        )
        upload_data = upload.get_json() or {}
        assert upload.status_code == 403
        assert upload_data.get('Code') == 'DEVICE_MEMBERSHIP_REQUIRED'

    def test_local_device_free_activation_is_idempotent(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-ACT-IDEMPOTENT-001'

        response = client.post(
            '/api/monitorBoard/upsertLocalRelay',
            json={'HardwareId': hardware_id, 'Name': 'Activation Device'},
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data

        first = activate_device(client, token, data['Data']['BusinessDeviceId'])
        second = client.post(
            '/api/monitorBoard/activate',
            json={'BusinessDeviceId': data['Data']['BusinessDeviceId']},
            headers=_auth_header(token),
        )
        second_data = second.get_json() or {}

        assert first.get('Success') is True
        assert second.status_code == 200
        assert second_data.get('Success') is True
        assert second_data.get('Message') == '设备已激活'

        # 修改时间：2026-07-10  修改原因：激活时间必须明确标识为 UTC，防止客户端把 UTC
        # 无时区字符串当成本地时间，造成远程采集页面与服务器时间不一致。
        records_response = client.get(
            f"/api/monitorBoard/activationRecords/{data['Data']['DeviceId']}",
            headers=_auth_header(token),
        )
        records_data = records_response.get_json() or {}
        assert records_response.status_code == 200
        assert records_data['Total'] == 1
        assert records_data['Data'][0]['ActionTime'].endswith('Z')
        assert records_data['Data'][0]['StartDate'].endswith('Z')
        assert records_data['Data'][0]['EndDate'].endswith('Z')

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

    def test_local_upload_notifies_user_dashboard_stream(self, auth_client):
        client, token, user_code = auth_client
        hardware_id = 'MB-LOCAL-SSE-001'
        _upsert_and_activate_local(client, token, hardware_id, 'Local SSE Device')

        with client.application.app_context():
            user = User.query.filter_by(login_name=user_code, is_deleted=False).first()
            assert user is not None
            user_id = user.id
            before_revision = get_user_revision(user_id)

        response = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Local SSE Device',
                'ReportName': 'Realtime Report',
                'Packets': [{'PayloadHex': build_frame(integer_value=456).hex()}],
            },
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success'), data
        assert data['Data']['Accepted'] == 1

        with client.application.app_context():
            assert get_user_revision(user_id) > before_revision

    def test_local_upload_streams_as_active_measurement_until_saved(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-LOCAL-REALTIME-001'
        report_id = 'local-realtime-report-001'
        _upsert_and_activate_local(client, token, hardware_id, 'Local Realtime Device')

        running = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Local Realtime Device',
                'ReportId': report_id,
                'ReportName': 'Realtime Draft',
                'Status': 'running',
                'Packets': [{'PayloadHex': build_frame(integer_value=321).hex()}],
            },
            headers=_auth_header(token),
        )
        running_data = running.get_json() or {}
        assert running.status_code == 200
        assert running_data.get('Success'), running_data

        snapshot = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token)).get_json()
        device = next(item for item in snapshot['Data']['Devices'] if item['HardwareId'] == hardware_id)
        active = device['ActiveMeasurement']
        assert active['IsLive'] is True
        assert active['SessionId'] is not None
        assert active['Status'] == 'running'
        assert active['PacketCount'] == 1
        assert device['ShowValue']
        with client.application.app_context():
            stored_device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
            stored_device_id = stored_device.id

        saved = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Local Realtime Device',
                'ReportId': report_id,
                'ReportName': 'Final Local Report',
                'Status': 'saved',
                'Packets': [],
            },
            headers=_auth_header(token),
        )
        saved_data = saved.get_json() or {}
        assert saved.status_code == 200
        assert saved_data.get('Success'), saved_data

        snapshot = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token)).get_json()
        device = next(item for item in snapshot['Data']['Devices'] if item['HardwareId'] == hardware_id)
        assert device['ActiveMeasurement'] is None
        reports = client.get(
            f"/api/monitorBoard/reports/{device['DeviceId']}",
            headers=_auth_header(token),
        ).get_json()
        assert reports['Total'] == 1
        assert reports['Data'][0]['ReportName'] == 'Final Local Report'
        with client.application.app_context():
            session = MonitorMeasurementSession.query.filter_by(
                device_id=stored_device_id, status='saved', is_deleted=False
            ).one()
            assert get_session_data_store().get_stream_range(session.id, stored_device_id) == (1, 1)

    def test_discarded_local_live_upload_is_not_stored(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-LOCAL-DISCARD-001'
        report_id = 'local-discard-report-001'
        _upsert_and_activate_local(client, token, hardware_id, 'Discard Local Device')

        running = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Discard Local Device',
                'ReportId': report_id,
                'ReportName': 'Discard Draft',
                'Status': 'running',
                'Packets': [{'PayloadHex': build_frame(integer_value=222).hex()}],
            },
            headers=_auth_header(token),
        )
        assert running.status_code == 200

        discarded = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Discard Local Device',
                'ReportId': report_id,
                'ReportName': 'Discard Draft',
                'Status': 'discarded',
                'Packets': [],
            },
            headers=_auth_header(token),
        )
        discarded_data = discarded.get_json() or {}
        assert discarded.status_code == 200
        assert discarded_data.get('Success'), discarded_data

        snapshot = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token)).get_json()
        device = next(item for item in snapshot['Data']['Devices'] if item['HardwareId'] == hardware_id)
        assert device['ActiveMeasurement'] is None
        assert device['ShowValue'] is None
        assert device['PacketCount'] == 0
        reports = client.get(
            f"/api/monitorBoard/reports/{device['DeviceId']}",
            headers=_auth_header(token),
        ).get_json()
        assert reports['Total'] == 0
        with client.application.app_context():
            stored_device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()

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
        assert rebound_data['Data']['Activation']['IsActive'] is False
        with client.application.app_context():
            assert db.session.get(Device, device_id).is_active is True
            membership = DeviceMembership.query.filter_by(
                device_id=device_id,
                is_deleted=False,
            ).first()
            assert membership is None or membership.expire_at is None
            assert MembershipRecord.query.filter_by(
                device_id=device_id,
                is_deleted=False,
            ).count() == 0

        after = client.get(
            f'/api/monitorBoard/reports/{device_id}',
            headers=_auth_header(token),
        )
        after_data = after.get_json() or {}
        assert after.status_code == 200
        assert after_data['Total'] == 0

        activation_records = client.get(
            f'/api/monitorBoard/activationRecords/{device_id}',
            headers=_auth_header(token),
        )
        activation_records_data = activation_records.get_json() or {}
        assert activation_records.status_code == 200
        assert activation_records_data['Total'] == 0

        upload_after_rebind = client.post(
            '/api/monitorBoard/uploadLocalRelayData',
            json={
                'HardwareId': hardware_id,
                'Name': 'Unbind Session Device',
                'ReportName': 'Report After Rebind',
                'Packets': [{'PayloadHex': build_frame().hex()}],
            },
            headers=_auth_header(token),
        )
        upload_after_rebind_data = upload_after_rebind.get_json() or {}
        assert upload_after_rebind.status_code == 403
        assert upload_after_rebind_data.get('Code') == 'DEVICE_MEMBERSHIP_REQUIRED'

    def test_rebind_repairs_legacy_unbind_activation_residue(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-LEGACY-UNBIND-ACTIVE-001'

        created = client.post(
            '/api/monitorBoard/upsertLocalRelay',
            json={'HardwareId': hardware_id, 'Name': 'Legacy Dirty Device'},
            headers=_auth_header(token),
        )
        created_data = created.get_json() or {}
        assert created.status_code == 200
        assert created_data.get('Success'), created_data
        device_id = created_data['Data']['DeviceId']
        activate_device(client, token, created_data['Data']['BusinessDeviceId'])

        with client.application.app_context():
            old_time = datetime.now(timezone.utc) - timedelta(days=1)
            for binding in DeviceBinding.query.filter_by(device_id=device_id):
                binding.is_deleted = True
                binding.update_date_time = old_time
            for record in MembershipRecord.query.filter_by(device_id=device_id):
                record.create_date_time = old_time
                record.start_date = old_time
                record.update_date_time = old_time
            db.session.commit()

        rebound = client.post(
            '/api/monitorBoard/upsertLocalRelay',
            json={'HardwareId': hardware_id, 'Name': 'Legacy Dirty Device'},
            headers=_auth_header(token),
        )
        rebound_data = rebound.get_json() or {}
        assert rebound.status_code == 200
        assert rebound_data.get('Success'), rebound_data
        assert rebound_data['Data']['Activation']['IsActive'] is False

        with client.application.app_context():
            membership = DeviceMembership.query.filter_by(
                device_id=device_id,
                is_deleted=False,
            ).first()
            assert membership is None or membership.expire_at is None
            assert MembershipRecord.query.filter_by(
                device_id=device_id,
                is_deleted=False,
            ).count() == 0

    def test_delete_local_relay_config_clears_server_state(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-DELETE-LOCAL-CONFIG-001'

        created = client.post(
            '/api/monitorBoard/upsertLocalRelay',
            json={'HardwareId': hardware_id, 'Name': 'Delete Local Config'},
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
                'Name': 'Delete Local Config',
                'ReportName': 'Delete Me',
                'Packets': [{'PayloadHex': build_frame().hex()}],
            },
            headers=_auth_header(token),
        )
        uploaded_data = uploaded.get_json() or {}
        assert uploaded.status_code == 200
        assert uploaded_data.get('Success'), uploaded_data

        deleted = client.post(
            '/api/monitorBoard/deleteLocalRelayConfig',
            json={
                'BusinessDeviceId': business_device_id,
                'HardwareId': hardware_id,
            },
            headers=_auth_header(token),
        )
        deleted_data = deleted.get_json() or {}
        assert deleted.status_code == 200
        assert deleted_data.get('Success'), deleted_data

        snapshot = client.get(
            '/api/monitorBoard/snapshot',
            headers=_auth_header(token),
        )
        snapshot_data = snapshot.get_json() or {}
        assert snapshot.status_code == 200
        assert all(
            item['HardwareId'] != hardware_id
            for item in snapshot_data['Data']['Devices']
        )

        with client.application.app_context():
            assert db.session.get(Device, device_id).is_active is False
            assert DeviceBinding.query.filter_by(
                device_id=device_id,
                is_deleted=False,
            ).count() == 0
            assert MonitorMeasurementSession.query.filter_by(
                device_id=device_id,
                is_deleted=False,
            ).count() == 0
            membership = DeviceMembership.query.filter_by(
                device_id=device_id,
                is_deleted=False,
            ).first()
            assert membership is None or membership.expire_at is None
            assert MembershipRecord.query.filter_by(
                device_id=device_id,
                is_deleted=False,
            ).count() == 0

        deleted_again = client.post(
            '/api/monitorBoard/deleteLocalRelayConfig',
            json={
                'BusinessDeviceId': business_device_id,
                'HardwareId': hardware_id,
            },
            headers=_auth_header(token),
        )
        deleted_again_data = deleted_again.get_json() or {}
        assert deleted_again.status_code == 200
        assert deleted_again_data.get('Success'), deleted_again_data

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

    def test_local_upload_preserves_duplicate_packets_and_client_times(self, auth_client):
        client, token, _ = auth_client
        hardware_id = 'MB-REPORT-DUP-001'
        report_id = 'local-report-dup-001'
        _upsert_and_activate_local(client, token, hardware_id, 'Duplicate Report Device')
        packet = build_frame(integer_value=123).hex()
        base_time = datetime(2026, 6, 24, 10, 0, tzinfo=timezone.utc)

        for offset in (0, 2):
            response = client.post(
                '/api/monitorBoard/uploadLocalRelayData',
                json={
                    'HardwareId': hardware_id,
                    'Name': 'Duplicate Report Device',
                    'ReportId': report_id,
                    'ReportName': 'Duplicate Report',
                    'Packets': [
                        {
                            'PayloadHex': packet,
                            'MeasuredAt': (base_time + timedelta(seconds=offset + i)).isoformat(),
                        }
                        for i in range(2)
                    ],
                },
                headers=_auth_header(token),
            )
            data = response.get_json() or {}
            assert response.status_code == 200
            assert data.get('Success'), data
            assert data['Data']['Accepted'] == 2

        snapshot = client.get('/api/monitorBoard/snapshot', headers=_auth_header(token)).get_json()
        device = next(item for item in snapshot['Data']['Devices'] if item['HardwareId'] == hardware_id)
        reports = client.get(
            f"/api/monitorBoard/reports/{device['DeviceId']}",
            headers=_auth_header(token),
        ).get_json()
        assert len(reports['Data']) == 1

        session_id = reports['Data'][0]['SessionId']
        detail = client.get(
            f'/api/monitorBoard/report/{session_id}',
            headers=_auth_header(token),
        ).get_json()
        assert detail['Total'] == 4
        assert len(detail['Data']) == 4
        assert len({row['TimeIso'] for row in detail['ChartPoints']}) == 4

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
        assert accepted.get_json()['Message'] == 'cached'

        with client.application.app_context():
            live_session = live_cache.get_live_session(device['DeviceId'])
            assert live_session is not None
            assert len(live_session['Packets']) == 1
            # 保存判断以 SQLite 实际记录为准；即使关系库计数暂时落后，
            # 已经可靠提交的数据也不能被误判成空报告。
            session = db.session.get(MonitorMeasurementSession, session_id)
            assert get_session_data_store().record_count(session_id) == 1
            session.record_count = 0
            db.session.commit()

        live_history = client.get(
            f"/api/monitorBoard/history/{device['DeviceId']}",
            headers=_auth_header(token),
        ).get_json()
        assert live_history['IsLive'] is True
        assert live_history['Total'] == 1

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
        with client.application.app_context():
            assert live_cache.get_live_session(device['DeviceId']) is None
            assert session_management_cache.get(session_id) is None
            report = MeasurementReport.query.filter_by(
                session_id=session_id, status='READY', is_deleted=False
            ).one()
            assert report.record_count == 1
            assert get_session_data_store().get_stream_range(
                session_id, device['DeviceId']
            ) == (1, 1)

        detail = client.get(
            f'/api/monitorBoard/report/{session_id}',
            headers=_auth_header(token),
        ).get_json()
        assert detail['Total'] == 1
