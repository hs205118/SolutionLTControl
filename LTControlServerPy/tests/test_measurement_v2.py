import hashlib
import sqlite3
import uuid
from datetime import datetime, timezone
from concurrent.futures import ThreadPoolExecutor
import sqlite3
from types import SimpleNamespace

from api import measurement_v2
from extensions import db
from models.device import Device
from models.measurement import MeasurementReport, MonitorMeasurementSession
from storage.sqlite_session_store import SessionDataStore, get_session_data_store
from storage.session_writer import SessionSqliteWriter
from storage.redis_hot_cache import hot_cache
from tests.conftest import activate_device


def _headers(token):
    return {'Authorization': f'Bearer {token}'}


def test_sync_checksum_uses_canonical_json_key_order():
    # 修改时间：2026-07-15  修改原因：服务端计算增量同步校验值时
    # 必须忽略 dict 插入顺序，否则 Flask jsonify 排序键后 Flutter 会将同一
    # 批数据误判为损坏，远程采集卡片便一直显示“暂无设备数据”。
    first = [{
        'stream_id': 9,
        'seq': 1,
        'payload_json': {'Value': 1.25, 'Time': '2026-07-15 01:02:03'},
        'crc32': 123,
    }]
    reordered = [{
        'crc32': 123,
        'payload_json': {'Time': '2026-07-15 01:02:03', 'Value': 1.25},
        'seq': 1,
        'stream_id': 9,
    }]

    expected = '632366fdf95596fd30c3b5f6b7985b83badc9400ac313b52ce4004d7d61c3c85'
    assert measurement_v2._canonical_records_checksum(first) == expected
    assert measurement_v2._canonical_records_checksum(reordered) == expected


def _create_local_session(client, token):
    hardware_id = f'V2-LOCAL-{uuid.uuid4().hex[:12]}'
    created = client.post(
        '/api/monitorBoard/upsertLocalRelay',
        json={'HardwareId': hardware_id, 'Name': 'V2 Device'},
        headers=_headers(token),
    ).get_json()['Data']
    activate_device(client, token, created['BusinessDeviceId'])
    running = client.post(
        '/api/monitorBoard/uploadLocalRelayData',
        json={
            'HardwareId': hardware_id,
            'Name': 'V2 Device',
            'ReportId': f'v2-report-{uuid.uuid4().hex[:16]}',
            'ReportName': 'V2 Report',
            'Status': 'running',
            'Packets': [],
        },
        headers=_headers(token),
    )
    assert running.status_code == 200
    return created, running.get_json()['Data']['SessionId']


def test_measurement_storage_guard_is_configurable(app, monkeypatch):
    monkeypatch.setattr(
        measurement_v2.shutil,
        'disk_usage',
        lambda _path: SimpleNamespace(total=100, used=95, free=5),
    )
    with app.app_context():
        app.config['MEASUREMENT_MIN_FREE_RATIO'] = 0.10
        assert measurement_v2._has_sufficient_storage('/unused') is False
        app.config['MEASUREMENT_MIN_FREE_RATIO'] = 0.0
        assert measurement_v2._has_sufficient_storage('/unused') is True


def test_session_sqlite_uses_first_creation_month_across_month_and_restart(tmp_path):
    store = SessionDataStore(tmp_path)
    session_id = 701
    may_created_at = datetime(2026, 5, 31, 23, 59, tzinfo=timezone.utc)
    writer = store.ensure_session(session_id, {'created_at': may_created_at.isoformat()})

    expected_dir = tmp_path.resolve() / '202605' / f'session_{session_id}'
    assert store.active_path(session_id) == expected_dir / 'active' / 'report.sqlite'
    assert store.active_path(session_id).is_file()

    # A later call must not move the database into June.
    june = datetime(2026, 6, 1, 0, 1, tzinfo=timezone.utc)
    assert store.session_dir(session_id, june) == expected_dir
    writer.close()

    # A fresh process discovers the originally created month from disk.
    restarted_store = SessionDataStore(tmp_path)
    assert restarted_store.session_dir(session_id, june) == expected_dir
    assert restarted_store.active_path(session_id).is_file()


def test_session_writer_group_commits_concurrent_uploads(tmp_path):
    active_path = tmp_path / 'active' / 'report.sqlite'
    writer = SessionSqliteWriter(
        702,
        active_path,
        {'session_id': 702},
        group_commit_size=20,
        group_commit_wait_ms=100,
    )
    group_calls = 0
    original_group = writer._append_group

    def counted_group(connection, group):
        nonlocal group_calls
        group_calls += 1
        return original_group(connection, group)

    writer._append_group = counted_group

    def append_one(index):
        return writer.append({
            'batch_id': f'concurrent-{index}',
            'producer_device_id': 'load-test',
            'source_epoch': 1,
            'streams': [{
                'stream_id': 1,
                'config_id': 1,
                'source_device_id': 'load-test',
                'channel_id': 'channel_1',
                'records': [{
                    'producer_seq': index,
                    'collect_time_ms': 1783912456000 + index,
                    'payload': {'Value': index},
                }],
            }],
        })

    with ThreadPoolExecutor(max_workers=20) as executor:
        results = list(executor.map(append_one, range(1, 21)))
    writer.close()

    assert sum(item['accepted_count'] for item in results) == 20
    assert group_calls < 20
    with sqlite3.connect(active_path) as connection:
        assert connection.execute(
            'SELECT COUNT(*) FROM measurement_records'
        ).fetchone()[0] == 20


def test_v2_batch_dedup_sync_seal_and_range_download(auth_client):
    client, token, _ = auth_client
    created, session_id = _create_local_session(client, token)
    stream_id = created['DeviceId']
    batch = {
        'session_id': session_id,
        'producer_device_id': 'client-install-1',
        'batch_id': 'client-install-1-epoch1-batch1',
        'source_epoch': 1,
        'streams': [{
            'stream_id': stream_id,
            'config_id': created['DeviceId'],
            'channel_id': 'channel_1',
            'config_name': 'V2 Device',
            'config_snapshot': {'name': 'V2 Device', 'range': 100},
            'records': [
                {'producer_seq': 1, 'collect_time_ms': 1783912456123, 'payload': {'Value': 1.25}},
                {'producer_seq': 2, 'collect_time_ms': 1783912456124, 'payload': {'Value': 2.5}},
            ],
        }],
    }
    first = client.post('/api/v2/measurement/batches', json=batch, headers=_headers(token))
    first_data = first.get_json()
    assert first.status_code == 200
    assert first_data['accepted_count'] == 2
    assert first_data['streams'][0]['first_seq'] == 1
    assert first_data['streams'][0]['last_seq'] == 2

    duplicate = client.post('/api/v2/measurement/batches', json=batch, headers=_headers(token))
    duplicate_data = duplicate.get_json()
    assert duplicate.status_code == 200
    assert duplicate_data['duplicate'] is True
    assert duplicate_data['accepted_count'] == 2

    sync = client.post(
        '/api/v2/measurement/sync',
        json={
            'session_id': session_id,
            'consumer_device_id': 'phone-a',
            'client_instance_id': 'install-a',
            'max_records': 5000,
            'max_bytes': 1024 * 1024,
            'streams': [{'stream_id': stream_id, 'acked_seq': 0}],
        },
        headers=_headers(token),
    )
    sync_data = sync.get_json()
    assert sync.status_code == 200
    assert sync_data['streams'][0]['record_count'] == 2
    assert sync_data['streams'][0]['to_seq'] == 2
    assert sync_data['streams'][0]['records'][0]['payload_json']['Value'] == 1.25
    assert sync_data['streams'][0]['checksum_algorithm'] == 'sha256-json-c14n-v1'
    assert sync_data['streams'][0]['checksum'] == (
        measurement_v2._canonical_records_checksum(
            sync_data['streams'][0]['records']
        )
    )

    completed = client.post(
        f'/api/v2/sessions/{session_id}/complete',
        json={'report_name': 'Final V2 Report'},
        headers=_headers(token),
    )
    completed_data = completed.get_json()
    assert completed.status_code == 200
    manifest = completed_data['manifest']
    assert manifest['report_status'] == 'READY'
    assert manifest['report_version'] == 1
    assert manifest['record_count'] == 2

    manifest_response = client.get(
        f'/api/v2/reports/{session_id}/manifest', headers=_headers(token)
    )
    assert manifest_response.status_code == 200
    assert manifest_response.get_json()['sha256'] == manifest['sha256']

    download_url = manifest['download_url']
    full = client.get(download_url, headers=_headers(token))
    assert full.status_code == 200
    assert full.headers['Accept-Ranges'] == 'bytes'
    assert hashlib.sha256(full.data).hexdigest() == manifest['sha256']

    partial = client.get(
        download_url,
        headers={**_headers(token), 'Range': 'bytes=0-99', 'If-Range': manifest['etag']},
    )
    assert partial.status_code == 206
    assert len(partial.data) == 100
    assert partial.headers['Content-Range'].startswith('bytes 0-99/')

    changed = client.get(
        download_url,
        headers={**_headers(token), 'Range': 'bytes=100-', 'If-Range': '"old-version"'},
    )
    assert changed.status_code == 200
    assert changed.data == full.data

    with client.application.app_context():
        session = db.session.get(MonitorMeasurementSession, session_id)
        report = MeasurementReport.query.filter_by(session_id=session_id, status='READY').one()
        assert session.report_status == 'READY'
        connection = sqlite3.connect(report.file_path)
        try:
            assert connection.execute('PRAGMA integrity_check').fetchone()[0] == 'ok'
            assert connection.execute('SELECT COUNT(*) FROM measurement_records').fetchone()[0] == 2
            assert connection.execute('SELECT COUNT(*) FROM upload_batches').fetchone()[0] == 1
            assert connection.execute('SELECT COUNT(*) FROM config_snapshots').fetchone()[0] == 1
        finally:
            connection.close()


def test_v2_rejects_upload_after_report_is_ready(auth_client):
    client, token, _ = auth_client
    created, session_id = _create_local_session(client, token)
    body = {
        'session_id': session_id,
        'producer_device_id': 'producer',
        'batch_id': 'only-batch',
        'streams': [{
            'stream_id': created['DeviceId'],
            'config_id': created['DeviceId'],
            'records': [{'producer_seq': 1, 'collect_time_ms': 1783912456123, 'payload': 'x'}],
        }],
    }
    assert client.post('/api/v2/measurement/batches', json=body, headers=_headers(token)).status_code == 200
    assert client.post(
        f'/api/v2/sessions/{session_id}/complete', headers=_headers(token)
    ).status_code == 200
    body['batch_id'] = 'late-batch'
    rejected = client.post('/api/v2/measurement/batches', json=body, headers=_headers(token))
    assert rejected.status_code == 409
    assert rejected.get_json()['code'] == 'SESSION_NOT_RUNNING'


def test_v2_cache_failure_does_not_lose_committed_data(auth_client, monkeypatch):
    client, token, _ = auth_client
    created, session_id = _create_local_session(client, token)
    monkeypatch.setattr(hot_cache, 'append_batch', lambda *args, **kwargs: False)
    body = {
        'session_id': session_id,
        'producer_device_id': 'producer-without-redis',
        'batch_id': 'durable-without-redis',
        'streams': [{
            'stream_id': created['DeviceId'],
            'config_id': created['DeviceId'],
            'records': [{
                'producer_seq': 1,
                'collect_time_ms': 1783912456123,
                'payload': {'Value': 9.9},
            }],
        }],
    }
    uploaded = client.post('/api/v2/measurement/batches', json=body, headers=_headers(token))
    assert uploaded.status_code == 200

    synced = client.post(
        '/api/v2/measurement/sync',
        json={
            'session_id': session_id,
            'streams': [{'stream_id': created['DeviceId'], 'acked_seq': 0}],
        },
        headers=_headers(token),
    ).get_json()
    assert synced['streams'][0]['source'] == 'sqlite'
    assert synced['streams'][0]['records'][0]['payload_json']['Value'] == 9.9
