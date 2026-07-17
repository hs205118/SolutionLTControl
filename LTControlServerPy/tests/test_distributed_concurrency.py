import shutil
import socket
import subprocess
import threading
import time

import pytest
import redis
from flask import Flask

from storage.distributed_write_queue import (
    DistributedWriteQueue,
    PartitionedWriteWorker,
    WriteJob,
    WriteQueueFull,
)
from security_rate_limit import FailureLimiter
from storage.sqlite_session_store import SessionDataStore
import upload_rate_limit
from dashboard.realtime import get_user_revision, notify_dashboard_users
from gateway_ingest.service import _is_replay


def _free_port() -> int:
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return int(sock.getsockname()[1])


@pytest.fixture()
def redis_url(tmp_path):
    executable = shutil.which('redis-server')
    if not executable:
        pytest.skip('redis-server is not installed')
    port = _free_port()
    process = subprocess.Popen(
        [
            executable,
            '--bind', '127.0.0.1',
            '--port', str(port),
            '--save', '',
            '--appendonly', 'no',
            '--dir', str(tmp_path),
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    url = f'redis://127.0.0.1:{port}/0'
    client = redis.Redis.from_url(url)
    for _ in range(50):
        try:
            client.ping()
            break
        except redis.RedisError:
            time.sleep(0.02)
    else:
        process.terminate()
        raise RuntimeError('test Redis did not start')
    try:
        yield url
    finally:
        process.terminate()
        process.wait(timeout=5)


def _app(redis_url: str, report_dir, role: str) -> Flask:
    app = Flask(__name__)
    app.config.update(
        REDIS_URL=redis_url,
        PROCESS_ROLE=role,
        MEASUREMENT_WRITE_MODE='redis_stream',
        MEASUREMENT_WRITE_PARTITIONS=2,
        MEASUREMENT_WRITE_RESULT_TIMEOUT_SECONDS=3,
        MEASUREMENT_WRITE_SEAL_TIMEOUT_SECONDS=5,
        MEASUREMENT_WRITE_STREAM_MAXLEN=1000,
        MEASUREMENT_WRITE_MAX_PENDING=100,
        MEASUREMENT_WRITE_MAX_PENDING_BYTES=4 * 1024 * 1024,
        MEASUREMENT_WRITE_CLAIM_IDLE_MS=5000,
        MEASUREMENT_REPORT_DIR=str(report_dir),
        MEASUREMENT_SQLITE_GROUP_COMMIT_SIZE=10,
        MEASUREMENT_SQLITE_GROUP_COMMIT_WAIT_MS=2,
        MEASUREMENT_HOT_CACHE_TTL_SECONDS=60,
        MEASUREMENT_MANAGEMENT_TTL_SECONDS=3600,
    )
    return app


def test_partitioned_writer_preserves_durable_reply_and_order(redis_url, tmp_path):
    writer_app = _app(redis_url, tmp_path / 'reports', 'writer')
    ingress_app = _app(redis_url, tmp_path / 'reports', 'web')
    store = SessionDataStore(tmp_path / 'reports')

    def handle(job: WriteJob):
        if job.operation == 'initialize':
            writer = store._ensure_session_local(job.session_id, job.payload['meta'])
            return {'file_path': str(writer.active_path)}
        if job.operation == 'append':
            return store._append_batch_local(
                job.session_id, job.payload['batch'], job.payload.get('meta')
            )
        raise AssertionError(job.operation)

    worker = PartitionedWriteWorker(writer_app, handle)
    thread = threading.Thread(target=worker.run, daemon=True)
    thread.start()
    try:
        with ingress_app.app_context():
            queue = DistributedWriteQueue()
            initialized = queue.submit('initialize', 41, {'meta': {'session_id': 41}})
            assert initialized['file_path'].endswith('report.sqlite')
            first = queue.submit('append', 41, {'batch': _batch('batch-1', 101), 'meta': {}})
            second = queue.submit('append', 41, {'batch': _batch('batch-2', 102), 'meta': {}})
            assert first['accepted_count'] == 1
            assert second['streams'][0]['first_seq'] == 2
        rows, source = store.read_after(41, 7, 0, 10, 1024 * 1024, prefer_cache=False)
        assert source == 'sqlite'
        assert [row['seq'] for row in rows] == [1, 2]
    finally:
        worker.stop()
        thread.join(timeout=3)


def test_same_partition_different_sessions_are_processed_in_parallel(redis_url, tmp_path):
    writer_app = _app(redis_url, tmp_path / 'reports', 'writer')
    ingress_app = _app(redis_url, tmp_path / 'reports', 'web')
    writer_app.config.update(
        MEASUREMENT_WRITE_READ_BATCH_SIZE=8,
        MEASUREMENT_WRITE_WORKER_THREADS=2,
    )
    with ingress_app.app_context():
        probe = DistributedWriteQueue()
        first_session = 1
        partition = probe._partition(first_session)
        second_session = next(
            value for value in range(2, 1000) if probe._partition(value) == partition
        )

    entered = threading.Barrier(2)

    def handle(job: WriteJob):
        entered.wait(timeout=1)
        time.sleep(0.1)
        return {'session_id': job.session_id}

    worker = PartitionedWriteWorker(writer_app, handle)
    worker_thread = threading.Thread(target=worker.run, daemon=True)
    worker_thread.start()
    results = []

    def submit(session_id: int):
        with ingress_app.app_context():
            results.append(
                DistributedWriteQueue().submit('append', session_id, {'batch': {}})
            )

    submitters = [
        threading.Thread(target=submit, args=(session_id,))
        for session_id in (first_session, second_session)
    ]
    try:
        for thread in submitters:
            thread.start()
        for thread in submitters:
            thread.join(timeout=3)
        assert sorted(result['session_id'] for result in results) == sorted(
            [first_session, second_session]
        )
    finally:
        worker.stop()
        worker_thread.join(timeout=3)


def test_hot_session_cannot_block_an_unrelated_partition(redis_url, tmp_path):
    writer_app = _app(redis_url, tmp_path / 'reports', 'writer')
    ingress_app = _app(redis_url, tmp_path / 'reports', 'web')
    writer_app.config.update(
        MEASUREMENT_WRITE_READ_BATCH_SIZE=8,
        MEASUREMENT_WRITE_WORKER_THREADS=2,
        MEASUREMENT_WRITE_MAX_INFLIGHT_PER_SESSION=2,
    )
    with ingress_app.app_context():
        probe = DistributedWriteQueue()
        hot_session = 1
        hot_partition = probe._partition(hot_session)
        cold_session = next(
            value for value in range(2, 1000)
            if probe._partition(value) != hot_partition
        )

    release_hot = threading.Event()
    hot_started = threading.Event()
    cold_finished = threading.Event()

    def handle(job: WriteJob):
        if job.session_id == hot_session:
            hot_started.set()
            assert release_hot.wait(timeout=3)
        else:
            cold_finished.set()
        return {'session_id': job.session_id}

    worker = PartitionedWriteWorker(writer_app, handle)
    worker_thread = threading.Thread(target=worker.run, daemon=True)
    worker_started = False
    results = []

    def submit(session_id: int):
        with ingress_app.app_context():
            results.append(
                DistributedWriteQueue().submit('append', session_id, {'batch': {}})
            )

    hot_submitters = [
        threading.Thread(target=submit, args=(hot_session,)) for _ in range(4)
    ]
    cold_submitter = threading.Thread(target=submit, args=(cold_session,))
    cold_started = False
    try:
        # 时间：2026-07-16 详细注释：先将四个热会话任务全部放入 Redis 再启动 writer；
        # 影响并发调度测试的确定性，关键原因是避免 writer 过快读到只有两条时
        # 测试就释放阻塞，导致未真正触发第三条的容量等待而随机失败。
        for thread in hot_submitters:
            thread.start()
        queue_deadline = time.monotonic() + 2
        while time.monotonic() < queue_deadline:
            if probe.client.xlen(probe.stream_key(hot_partition)) >= 4:
                break
            time.sleep(0.01)
        else:
            raise AssertionError('hot session jobs were not fully queued')
        worker_thread.start()
        worker_started = True
        assert hot_started.wait(timeout=2)
        deadline = time.monotonic() + 2
        while time.monotonic() < deadline:
            with worker._schedule_lock:
                if worker._session_inflight_counts.get(hot_session) == 2:
                    break
            time.sleep(0.01)
        else:
            raise AssertionError('hot session did not reach its per-session quota')

        cold_submitter.start()
        cold_started = True
        assert cold_finished.wait(timeout=1), (
            'hot session consumed capacity needed by an unrelated partition'
        )
    finally:
        release_hot.set()
        for thread in hot_submitters:
            thread.join(timeout=3)
        if cold_started:
            cold_submitter.join(timeout=3)
        worker.stop()
        if worker_started:
            worker_thread.join(timeout=3)

    assert len(results) == 5
    metrics = worker.scheduler_metrics()
    assert metrics['capacity_wait_count'] >= 1


def test_auth_failure_limiter_is_shared_between_app_instances(redis_url, tmp_path):
    first_app = _app(redis_url, tmp_path / 'reports', 'web')
    second_app = _app(redis_url, tmp_path / 'reports', 'web')
    first = FailureLimiter(3, 60, 30, namespace='test-shared-auth')
    second = FailureLimiter(3, 60, 30, namespace='test-shared-auth')
    key = ('login', 'same-user', '127.0.0.1')

    with first_app.app_context():
        first.clear(key)
        first.record_failure(key)
    with second_app.app_context():
        second.record_failure(key)
    with first_app.app_context():
        first.record_failure(key)
    with second_app.app_context():
        assert 0 < second.retry_after(key) <= 30


def test_auth_failure_limiter_fails_closed_when_redis_is_required():
    app = Flask(__name__)
    app.config.update(
        REDIS_URL='',
        DISTRIBUTED_COORDINATION_REQUIRED=True,
        AUTH_RATE_LIMIT_REDIS_FAILURE_MODE='block',
    )
    limiter = FailureLimiter(3, 60, 30, namespace='test-fail-closed')
    with app.app_context():
        assert limiter.retry_after(('login', 'same-user')) == 30


def test_queue_applies_backpressure_before_adding_more_work(redis_url, tmp_path):
    app = _app(redis_url, tmp_path / 'reports', 'web')
    app.config['MEASUREMENT_WRITE_MAX_PENDING'] = 100
    with app.app_context():
        queue = DistributedWriteQueue()
        partition = queue._partition(55)
        queue.client.set(queue.depth_key(partition), queue.max_pending)
        with pytest.raises(WriteQueueFull):
            queue.submit('append', 55, {'batch': {}, 'meta': {}})
        assert queue.client.xlen(queue.stream_key(partition)) == 0


def test_rate_limit_and_replay_state_are_shared_through_redis(
    redis_url, tmp_path, monkeypatch
):
    first_app = _app(redis_url, tmp_path / 'reports', 'web')
    second_app = _app(redis_url, tmp_path / 'reports', 'web')
    first_app.config['DISTRIBUTED_COORDINATION_REQUIRED'] = True
    second_app.config['DISTRIBUTED_COORDINATION_REQUIRED'] = True
    monkeypatch.setattr(upload_rate_limit, '_fetch_limit_ms_from_db', lambda _user_id: 1000)
    upload_rate_limit.clear_config_cache()

    try:
        with first_app.app_context():
            assert upload_rate_limit.check_device_limit('shared-device', 9) == (True, 0)
            assert _is_replay('shared-device', 'shared-signature') is False
            before_revision = get_user_revision(9)
            notify_dashboard_users([9])
        with second_app.app_context():
            allowed, retry_ms = upload_rate_limit.check_device_limit('shared-device', 9)
            assert allowed is False
            assert 0 < retry_ms <= 1000
            assert _is_replay('shared-device', 'shared-signature') is True
            assert get_user_revision(9) == before_revision + 1
    finally:
        # The DB fetch is monkeypatched only for this test; do not leave its
        # synthetic 1000 ms value in the process-wide config cache.
        with first_app.app_context():
            upload_rate_limit.clear_config_cache()


def _batch(batch_id: str, value: int) -> dict:
    return {
        'batch_id': batch_id,
        'producer_device_id': 'relay-test',
        'streams': [{
            'stream_id': 7,
            'config_id': 7,
            'source_device_id': 'relay-test',
            'channel_id': 'channel_1',
            'stream_name': 'test',
            'records': [{
                'collect_time_ms': int(time.time() * 1000),
                'payload': {'Value': value},
            }],
        }],
    }
