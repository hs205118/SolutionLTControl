from __future__ import annotations

import hashlib
import json
import os
import socket
import threading
import time
import uuid
from collections import deque
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from typing import Callable

import redis
from flask import current_app
from redis_support import get_redis_client


class WriteQueueUnavailable(RuntimeError):
    pass


class WriteQueueFull(RuntimeError):
    pass


class WriteQueueTimeout(TimeoutError):
    pass


def _redis_client(*, blocking: bool = False):
    url = (current_app.config.get('REDIS_URL') or '').strip()
    if not url:
        raise WriteQueueUnavailable('REDIS_URL is required for redis_stream write mode')
    return get_redis_client(
        url,
        profile='measurement-write-blocking' if blocking else 'measurement-write-command',
        socket_timeout=(
            5 if not blocking else
            max(
                10,
                max(
                    int(current_app.config.get('MEASUREMENT_WRITE_RESULT_TIMEOUT_SECONDS', 30)),
                    int(current_app.config.get('MEASUREMENT_WRITE_SEAL_TIMEOUT_SECONDS', 300)),
                ) + 5,
            )
        ),
        max_connections=int(current_app.config.get('REDIS_MAX_CONNECTIONS', 500)),
    )


def write_queue_enabled() -> bool:
    return str(current_app.config.get('MEASUREMENT_WRITE_MODE', 'sync')).lower() == 'redis_stream'


def is_writer_process() -> bool:
    return str(current_app.config.get('PROCESS_ROLE', 'web')).lower() == 'writer'


@dataclass(frozen=True)
class WriteJob:
    operation: str
    session_id: int
    payload: dict


class DistributedWriteQueue:
    """Synchronous request/reply facade over partitioned Redis Streams.

    The HTTP/TCP ingress process waits for the durable writer result, preserving
    the existing API guarantee that Success=true means SQLite has committed.
    session_id hashing keeps all mutations for one report on one ordered stream.
    """

    _enqueue_script = """
    local current = tonumber(redis.call('GET', KEYS[1]) or '0')
    local bytes = tonumber(redis.call('GET', KEYS[2]) or '0')
    local maximum = tonumber(ARGV[1])
    local maximum_bytes = tonumber(ARGV[2])
    local job_bytes = tonumber(ARGV[3])
    if current >= maximum or bytes + job_bytes > maximum_bytes then return -1 end
    current = redis.call('INCR', KEYS[1])
    redis.call('INCRBY', KEYS[2], job_bytes)
    redis.call('EXPIRE', KEYS[1], tonumber(ARGV[4]))
    redis.call('EXPIRE', KEYS[2], tonumber(ARGV[4]))
    return redis.call('XADD', KEYS[3], 'MAXLEN', '~', ARGV[5], '*', 'job', ARGV[6])
    """
    _release_script = """
    local current = tonumber(redis.call('GET', KEYS[1]) or '0')
    local bytes = tonumber(redis.call('GET', KEYS[2]) or '0')
    local job_bytes = tonumber(ARGV[1])
    if current <= 1 then
      redis.call('DEL', KEYS[1])
    else
      redis.call('DECR', KEYS[1])
    end
    if bytes <= job_bytes then
      redis.call('DEL', KEYS[2])
    else
      redis.call('DECRBY', KEYS[2], job_bytes)
    end
    return 1
    """

    def __init__(self):
        self.client = _redis_client()
        self.blocking_client = _redis_client(blocking=True)
        self.partitions = max(1, int(current_app.config['MEASUREMENT_WRITE_PARTITIONS']))
        self.timeout = max(
            1, int(current_app.config['MEASUREMENT_WRITE_RESULT_TIMEOUT_SECONDS'])
        )
        self.maxlen = max(1000, int(current_app.config['MEASUREMENT_WRITE_STREAM_MAXLEN']))
        self.max_pending = max(100, int(current_app.config['MEASUREMENT_WRITE_MAX_PENDING']))
        self.max_pending_bytes = max(
            1024 * 1024,
            int(current_app.config['MEASUREMENT_WRITE_MAX_PENDING_BYTES']),
        )

    def _partition(self, session_id: int) -> int:
        digest = hashlib.blake2b(str(int(session_id)).encode(), digest_size=8).digest()
        return int.from_bytes(digest, 'big') % self.partitions

    @staticmethod
    def stream_key(partition: int) -> str:
        return f'lt:measurement:writes:{int(partition)}'

    @staticmethod
    def depth_key(partition: int) -> str:
        return f'lt:measurement:depth:{int(partition)}'

    @staticmethod
    def depth_bytes_key(partition: int) -> str:
        return f'lt:measurement:depth-bytes:{int(partition)}'

    @staticmethod
    def result_key(job_id: str) -> str:
        return f'lt:measurement:result:{job_id}'

    @staticmethod
    def heartbeat_key(partition: int) -> str:
        return f'lt:measurement:writer-heartbeat:{int(partition)}'

    def submit(
        self,
        operation: str,
        session_id: int,
        payload: dict,
        *,
        timeout: int | None = None,
    ) -> dict:
        partition = self._partition(session_id)
        depth_key = self.depth_key(partition)
        depth_bytes_key = self.depth_bytes_key(partition)
        job_id = uuid.uuid4().hex
        envelope = {
            'job_id': job_id,
            'operation': str(operation),
            'session_id': int(session_id),
            'payload': payload,
            'submitted_at_ms': int(time.time() * 1000),
        }
        # queued_bytes includes its own JSON field. Iterate to the (normally
        # two-pass) fixed point so the byte budget matches the actual payload.
        queued_bytes = 0
        while True:
            envelope['queued_bytes'] = queued_bytes
            serialized = json.dumps(envelope, ensure_ascii=False, separators=(',', ':'))
            actual_bytes = len(serialized.encode('utf-8'))
            if actual_bytes == queued_bytes:
                break
            queued_bytes = actual_bytes
        try:
            queued = self.client.eval(
                self._enqueue_script,
                3,
                depth_key,
                depth_bytes_key,
                self.stream_key(partition),
                self.max_pending,
                self.max_pending_bytes,
                queued_bytes,
                3600,
                self.maxlen,
                serialized,
            )
        except redis.RedisError as exc:
            raise WriteQueueUnavailable(f'Redis write queue is unavailable: {exc}') from exc
        if queued == -1 or str(queued) == '-1':
            raise WriteQueueFull(
                f'measurement write partition {partition} reached its count or byte capacity'
            )
        try:
            wait_timeout = max(1, int(timeout or self.timeout))
            response = self.blocking_client.blpop(
                self.result_key(job_id), timeout=wait_timeout
            )
        except redis.RedisError as exc:
            raise WriteQueueUnavailable(f'Redis write queue failed: {exc}') from exc
        if response is None:
            # Do not decrement depth here: the durable job still belongs to the
            # writer and may finish after the caller times out.
            raise WriteQueueTimeout(
                f'measurement writer did not reply within {wait_timeout} seconds'
            )
        result = json.loads(response[1])
        if not result.get('ok'):
            raise RuntimeError(result.get('error') or 'measurement writer failed')
        return result.get('result') or {}


class PartitionedWriteWorker:
    group_name = 'lt-measurement-writers-v1'
    _renew_lease_script = """
    if redis.call('GET', KEYS[1]) == ARGV[1] then
      return redis.call('PEXPIRE', KEYS[1], ARGV[2])
    end
    return 0
    """
    _release_lease_script = """
    if redis.call('GET', KEYS[1]) == ARGV[1] then
      return redis.call('DEL', KEYS[1])
    end
    return 0
    """

    def __init__(self, app, handler: Callable[[WriteJob], dict]):
        self.app = app
        self.handler = handler
        with app.app_context():
            queue = DistributedWriteQueue()
            self.client = queue.client
            self.partitions = queue.partitions
            self.partition_ids = self._parse_partition_set(
                app.config.get('MEASUREMENT_WRITE_PARTITION_SET', ''),
                self.partitions,
            )
            self.claim_idle_ms = max(
                5000, int(app.config['MEASUREMENT_WRITE_CLAIM_IDLE_MS'])
            )
            self.read_batch_size = max(
                1, int(app.config.get('MEASUREMENT_WRITE_READ_BATCH_SIZE', 32))
            )
            self.worker_threads = max(
                1, int(app.config.get('MEASUREMENT_WRITE_WORKER_THREADS', 16))
            )
            self.max_inflight_per_session = min(
                self.worker_threads,
                max(
                    1,
                    int(
                        app.config.get(
                            'MEASUREMENT_WRITE_MAX_INFLIGHT_PER_SESSION', 4
                        )
                    ),
                ),
            )
        self.consumer_prefix = (
            f'{socket.gethostname()}-{os.getpid()}-{uuid.uuid4().hex[:8]}'
        )
        self.stop_event = threading.Event()
        self._executor: ThreadPoolExecutor | None = None
        self._schedule_lock = threading.Lock()
        self._schedule_idle = threading.Condition(self._schedule_lock)
        self._session_queues: dict[int, deque[tuple]] = {}
        self._active_sessions: set[int] = set()
        self._inflight_count = 0
        self._session_inflight_counts: dict[int, int] = {}
        self._capacity_wait_count = 0
        self._capacity_wait_seconds = 0.0
        self._inflight_slots = threading.BoundedSemaphore(self.worker_threads * 2)

    def run(self) -> None:
        with ThreadPoolExecutor(
            max_workers=self.worker_threads,
            thread_name_prefix='measurement-job',
        ) as executor:
            self._executor = executor
            threads = [
                threading.Thread(
                    target=self._run_partition,
                    args=(partition,),
                    name=f'measurement-writer-{partition}',
                    daemon=False,
                )
                for partition in self.partition_ids
            ]
            for thread in threads:
                thread.start()
            for thread in threads:
                thread.join()
            self._wait_for_inflight()
            self._executor = None

    def stop(self) -> None:
        self.stop_event.set()

    def _run_partition(self, partition: int) -> None:
        stream = DistributedWriteQueue.stream_key(partition)
        consumer = f'{self.consumer_prefix}-p{partition}'
        while not self.stop_event.is_set():
            lease_key = DistributedWriteQueue.heartbeat_key(partition)
            try:
                if not self.client.set(lease_key, consumer, nx=True, px=15000):
                    self.stop_event.wait(1.0)
                    continue
            except redis.RedisError:
                self.stop_event.wait(1.0)
                continue
            lease_stop = threading.Event()
            lease_lost = threading.Event()
            heartbeat = threading.Thread(
                target=self._renew_lease,
                args=(lease_key, consumer, lease_stop, lease_lost),
                name=f'measurement-writer-lease-{partition}',
                daemon=True,
            )
            heartbeat.start()
            try:
                try:
                    self.client.xgroup_create(stream, self.group_name, id='0-0', mkstream=True)
                except redis.ResponseError as exc:
                    if 'BUSYGROUP' not in str(exc):
                        raise
                self._claim_stale(stream, consumer, partition)
                while not self.stop_event.is_set() and not lease_lost.is_set():
                    rows = self.client.xreadgroup(
                        self.group_name,
                        consumer,
                        {stream: '>'},
                        count=self.read_batch_size,
                        block=1000,
                    )
                    for _stream, messages in rows:
                        for message_id, fields in messages:
                            self._dispatch(stream, consumer, partition, message_id, fields)
            except redis.RedisError:
                self.app.logger.exception(
                    'Measurement writer Redis failure partition=%s', partition
                )
                self.stop_event.wait(1.0)
            finally:
                lease_stop.set()
                heartbeat.join(timeout=2)
                try:
                    self.client.eval(
                        self._release_lease_script, 1, lease_key, consumer
                    )
                except redis.RedisError:
                    pass

    def _renew_lease(
        self,
        lease_key: str,
        consumer: str,
        lease_stop: threading.Event,
        lease_lost: threading.Event,
    ) -> None:
        while not lease_stop.wait(5.0):
            try:
                renewed = self.client.eval(
                    self._renew_lease_script, 1, lease_key, consumer, 15000
                )
                if not int(renewed):
                    lease_lost.set()
                    return
            except redis.RedisError:
                # Do not transfer ownership during a temporary Redis outage.
                # The lease naturally expires only if coordination stays down.
                continue

    @staticmethod
    def _parse_partition_set(raw, partition_count: int) -> list[int]:
        value = str(raw or '').strip()
        if not value:
            return list(range(partition_count))
        selected: set[int] = set()
        for token in value.split(','):
            token = token.strip()
            if not token:
                continue
            if '-' in token:
                left, right = token.split('-', 1)
                selected.update(range(int(left), int(right) + 1))
            else:
                selected.add(int(token))
        if not selected or min(selected) < 0 or max(selected) >= partition_count:
            raise ValueError('MEASUREMENT_WRITE_PARTITION_SET contains an invalid partition')
        return sorted(selected)

    def _claim_stale(self, stream: str, consumer: str, partition: int) -> None:
        start_id = '0-0'
        while not self.stop_event.is_set():
            try:
                claimed = self.client.xautoclaim(
                    stream,
                    self.group_name,
                    consumer,
                    min_idle_time=self.claim_idle_ms,
                    start_id=start_id,
                    count=10,
                )
            except redis.ResponseError:
                # Redis < 6.2 has no XAUTOCLAIM. New jobs still work; deployment
                # health checks require a modern Redis before enabling HA.
                return
            start_id, messages = claimed[0], claimed[1]
            for message_id, fields in messages:
                self._dispatch(stream, consumer, partition, message_id, fields)
            if start_id == '0-0' or not messages:
                return

    def _dispatch(
        self,
        stream: str,
        consumer: str,
        partition: int,
        message_id: str,
        fields: dict,
    ) -> None:
        """Run different sessions concurrently while chaining one session in order."""
        try:
            session_id = int(json.loads(fields['job'])['session_id'])
        except Exception:
            # Malformed jobs still need the normal error reply/ACK path. Give
            # each one an independent scheduling key so it cannot block a session.
            session_id = -int(str(message_id).split('-', 1)[0])
        wait_started = time.monotonic()
        with self._schedule_idle:
            while (
                self._session_inflight_counts.get(session_id, 0)
                >= self.max_inflight_per_session
            ):
                self._schedule_idle.wait(timeout=1.0)
            self._session_inflight_counts[session_id] = (
                self._session_inflight_counts.get(session_id, 0) + 1
            )
        self._inflight_slots.acquire()
        waited_seconds = time.monotonic() - wait_started
        if waited_seconds >= 0.001:
            with self._schedule_lock:
                self._capacity_wait_count += 1
                self._capacity_wait_seconds += waited_seconds
            if waited_seconds >= 0.1:
                self.app.logger.warning(
                    'Measurement scheduler capacity wait partition=%s session_id=%s '
                    'wait_ms=%s per_session_limit=%s',
                    partition,
                    session_id,
                    int(waited_seconds * 1000),
                    self.max_inflight_per_session,
                )
        executor = self._executor
        if executor is None:
            self._inflight_slots.release()
            with self._schedule_idle:
                self._release_session_reservation(session_id)
            self._process(stream, consumer, partition, message_id, fields)
            return
        with self._schedule_lock:
            job_args = (stream, consumer, partition, message_id, fields)
            self._inflight_count += 1
            if session_id in self._active_sessions:
                self._session_queues.setdefault(session_id, deque()).append(job_args)
                return
            self._active_sessions.add(session_id)
        executor.submit(self._run_scheduled, session_id, job_args)

    def _run_scheduled(self, session_id: int, job_args: tuple) -> None:
        try:
            self._process(*job_args)
        finally:
            next_args = None
            with self._schedule_lock:
                queued = self._session_queues.get(session_id)
                if queued:
                    next_args = queued.popleft()
                    if not queued:
                        self._session_queues.pop(session_id, None)
                else:
                    self._active_sessions.discard(session_id)
                self._inflight_count -= 1
                self._release_session_reservation(session_id)
                if self._inflight_count == 0:
                    self._schedule_idle.notify_all()
            self._inflight_slots.release()
            if next_args is not None:
                executor = self._executor
                if executor is not None:
                    executor.submit(self._run_scheduled, session_id, next_args)

    def _release_session_reservation(self, session_id: int) -> None:
        remaining = self._session_inflight_counts.get(session_id, 0) - 1
        if remaining > 0:
            self._session_inflight_counts[session_id] = remaining
        else:
            self._session_inflight_counts.pop(session_id, None)
        self._schedule_idle.notify_all()

    def scheduler_metrics(self) -> dict[str, float | int]:
        """Return process-local scheduler pressure for logs/tests/metrics adapters."""
        with self._schedule_lock:
            return {
                'inflight': self._inflight_count,
                'active_sessions': len(self._active_sessions),
                'capacity_wait_count': self._capacity_wait_count,
                'capacity_wait_seconds': self._capacity_wait_seconds,
            }

    def _wait_for_inflight(self) -> None:
        with self._schedule_idle:
            while self._inflight_count:
                self._schedule_idle.wait(timeout=1.0)

    def _process(
        self,
        stream: str,
        consumer: str,
        partition: int,
        message_id: str,
        fields: dict,
    ) -> None:
        envelope = None
        try:
            envelope = json.loads(fields['job'])
            job = WriteJob(
                operation=str(envelope['operation']),
                session_id=int(envelope['session_id']),
                payload=envelope.get('payload') or {},
            )
            with self.app.app_context():
                result = self.handler(job)
            response = {'ok': True, 'result': result}
        except Exception as exc:
            self.app.logger.exception(
                'Measurement writer job failed partition=%s message_id=%s',
                partition,
                message_id,
            )
            response = {'ok': False, 'error': f'{type(exc).__name__}: {exc}'}
        job_id = (envelope or {}).get('job_id')
        pipe = self.client.pipeline(transaction=True)
        if job_id:
            result_key = DistributedWriteQueue.result_key(job_id)
            pipe.rpush(result_key, json.dumps(response, ensure_ascii=False, separators=(',', ':')))
            pipe.expire(result_key, 300)
        pipe.xack(stream, self.group_name, message_id)
        pipe.eval(
            DistributedWriteQueue._release_script,
            2,
            DistributedWriteQueue.depth_key(partition),
            DistributedWriteQueue.depth_bytes_key(partition),
            int((envelope or {}).get('queued_bytes') or 0),
        )
        pipe.execute()
