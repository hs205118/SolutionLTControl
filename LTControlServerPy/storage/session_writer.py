from __future__ import annotations

import base64
import hashlib
import json
import os
import queue
import shutil
import sqlite3
import threading
import time
import zlib
from concurrent.futures import Future
from pathlib import Path


SCHEMA_VERSION = 1


# 修改时间：2026-07-14  修改原因：说明会话 SQLite 表在完整数据链路中的职责。
# report_meta/streams/config_snapshots 保存报告自描述信息；measurement_records 保存原始
# 高频测量点；upload_batches 提供批次幂等；measurement_aggregates 在封存时生成统计。
# 这些表属于每个会话自己的 SQLite 文件，不是 Config.SQLALCHEMY_DATABASE_URI 指向的 MySQL。
SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS report_meta (
    meta_key TEXT PRIMARY KEY,
    meta_value TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS streams (
    stream_id INTEGER PRIMARY KEY,
    config_id INTEGER NOT NULL,
    source_device_id TEXT NOT NULL,
    channel_id TEXT,
    stream_name TEXT,
    unit TEXT,
    data_type TEXT,
    sample_rate REAL,
    created_at INTEGER NOT NULL,
    ended_at INTEGER
);
CREATE TABLE IF NOT EXISTS measurement_records (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    stream_id INTEGER NOT NULL,
    seq INTEGER NOT NULL,
    producer_seq INTEGER,
    source_epoch INTEGER NOT NULL DEFAULT 1,
    collect_time_ms INTEGER NOT NULL,
    receive_time_ms INTEGER NOT NULL,
    payload BLOB NOT NULL,
    crc32 INTEGER,
    payload_format TEXT NOT NULL DEFAULT 'binary',
    UNIQUE(stream_id, seq),
    UNIQUE(stream_id, source_epoch, producer_seq),
    FOREIGN KEY(stream_id) REFERENCES streams(stream_id)
);
CREATE INDEX IF NOT EXISTS idx_records_stream_seq
ON measurement_records(stream_id, seq);
CREATE INDEX IF NOT EXISTS idx_records_stream_time
ON measurement_records(stream_id, collect_time_ms);
CREATE TABLE IF NOT EXISTS upload_batches (
    batch_id TEXT PRIMARY KEY,
    producer_device_id TEXT NOT NULL,
    received_at INTEGER NOT NULL,
    record_count INTEGER NOT NULL,
    result_json TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS config_snapshots (
    config_id INTEGER PRIMARY KEY,
    config_name TEXT NOT NULL,
    config_json TEXT NOT NULL,
    created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS measurement_aggregates (
    stream_id INTEGER NOT NULL,
    interval_seconds INTEGER NOT NULL,
    bucket_time_ms INTEGER NOT NULL,
    min_value REAL,
    max_value REAL,
    avg_value REAL,
    first_value REAL,
    last_value REAL,
    sample_count INTEGER NOT NULL,
    PRIMARY KEY(stream_id, interval_seconds, bucket_time_ms)
);
"""


def _payload_bytes(value) -> tuple[bytes, str]:
    if isinstance(value, bytes):
        return value, 'binary'
    if isinstance(value, bytearray):
        return bytes(value), 'binary'
    if isinstance(value, (dict, list, int, float, bool)) or value is None:
        return json.dumps(value, ensure_ascii=False, separators=(',', ':')).encode('utf-8'), 'json'
    return str(value).encode('utf-8'), 'text'


def serialize_record(row) -> dict:
    payload = bytes(row['payload'])
    result = {
        'stream_id': int(row['stream_id']),
        'seq': int(row['seq']),
        'producer_seq': row['producer_seq'],
        'source_epoch': int(row['source_epoch']),
        'collect_time_ms': int(row['collect_time_ms']),
        'receive_time_ms': int(row['receive_time_ms']),
        'payload': base64.b64encode(payload).decode('ascii'),
        'payload_encoding': 'base64',
        'crc32': int(row['crc32']) if row['crc32'] is not None else None,
    }
    if row['payload_format'] == 'json':
        try:
            result['payload_json'] = json.loads(payload.decode('utf-8'))
        except Exception:
            pass
    elif row['payload_format'] == 'text':
        try:
            result['payload_text'] = payload.decode('utf-8')
        except Exception:
            pass
    return result


class SessionSqliteWriter:
    """Owns the only write connection for one active test.

    修改时间：2026-07-14  修改原因：补充单写线程的可靠性设计说明。
    同一会话的手机/电脑批量上传和中转 TCP/HTTP 上报可能并发到达。所有写请求进入
    _tasks 队列，由本线程和唯一 SQLite connection 串行执行，避免多线程争抢写锁并
    保证调用方只有在事务 commit 后才收到成功结果。
    """

    def __init__(self, session_id: int, active_path: Path, meta: dict | None = None,
                 group_commit_size: int = 100, group_commit_wait_ms: int = 20):
        self.session_id = int(session_id)
        self.active_path = active_path
        self._meta = dict(meta or {})
        self._tasks: queue.Queue = queue.Queue()
        self._group_commit_size = max(1, min(int(group_commit_size), 1000))
        self._group_commit_wait_seconds = max(
            0.0, min(float(group_commit_wait_ms) / 1000.0, 0.2)
        )
        self._ready = Future()
        self._thread = threading.Thread(
            target=self._run,
            name=f'session-sqlite-writer-{self.session_id}',
            daemon=True,
        )
        self._thread.start()

    @property
    def is_alive(self) -> bool:
        return self._thread.is_alive()

    def wait_ready(self, timeout: float = 10.0) -> None:
        """Wait until the SQLite file and schema have been created."""
        self._ready.result(timeout=timeout)

    def append(self, batch: dict, timeout: float = 30.0) -> dict:
        self.wait_ready(timeout=min(timeout, 10.0))
        return self._submit('append', batch).result(timeout=timeout)

    def seal(self, version_path: Path, report_version: int, completed_at_ms: int,
             final_meta: dict | None = None,
             timeout: float = 300.0) -> dict:
        self.wait_ready(timeout=min(timeout, 10.0))
        return self._submit('seal', {
            'version_path': version_path,
            'report_version': report_version,
            'completed_at_ms': completed_at_ms,
            'final_meta': final_meta or {},
        }).result(timeout=timeout)

    def close(self, timeout: float = 10.0) -> None:
        if not self._thread.is_alive():
            return
        self.wait_ready(timeout=timeout)
        self._submit('close', None).result(timeout=timeout)
        self._thread.join(timeout=timeout)

    def _submit(self, operation: str, payload) -> Future:
        future = Future()
        if not self._thread.is_alive():
            future.set_exception(RuntimeError('session writer is closed'))
            return future
        self._tasks.put((operation, payload, future))
        return future

    def _run(self):
        connection = None
        try:
            self.active_path.parent.mkdir(parents=True, exist_ok=True)
            connection = sqlite3.connect(str(self.active_path), timeout=5.0)
            connection.row_factory = sqlite3.Row
            # WAL 允许看板读取与采集写入并行；synchronous=FULL 确保返回成功前尽可能
            # 将事务可靠落盘。封存报告时会 checkpoint 并切回独立单文件格式。
            connection.execute('PRAGMA journal_mode=WAL')
            connection.execute('PRAGMA synchronous=FULL')
            connection.execute('PRAGMA foreign_keys=ON')
            connection.execute('PRAGMA busy_timeout=5000')
            connection.execute('PRAGMA temp_store=MEMORY')
            connection.executescript(SCHEMA_SQL)
            self._write_meta(connection, self._meta)
            connection.commit()
            self._ready.set_result(True)
            pending_task = None
            while True:
                if pending_task is None:
                    operation, payload, future = self._tasks.get()
                else:
                    operation, payload, future = pending_task
                    pending_task = None
                try:
                    if operation == 'append':
                        group = [(payload, future)]
                        deadline = time.monotonic() + self._group_commit_wait_seconds
                        while len(group) < self._group_commit_size:
                            remaining = deadline - time.monotonic()
                            if remaining <= 0:
                                break
                            try:
                                queued = self._tasks.get(timeout=remaining)
                            except queue.Empty:
                                break
                            queued_operation, queued_payload, queued_future = queued
                            if queued_operation != 'append':
                                pending_task = queued
                                break
                            group.append((queued_payload, queued_future))
                        self._append_group(connection, group)
                    elif operation == 'seal':
                        prepared = self._prepare_seal(connection, **payload)
                        connection.close()
                        connection = None
                        result = self._finalize_sealed_file(**prepared)
                        future.set_result(result)
                        return
                    elif operation == 'close':
                        connection.commit()
                        connection.execute('PRAGMA wal_checkpoint(TRUNCATE)')
                        connection.close()
                        connection = None
                        future.set_result(None)
                        return
                    else:
                        raise ValueError(f'unknown writer operation: {operation}')
                except Exception as exc:
                    if connection is not None:
                        connection.rollback()
                    future.set_exception(exc)
        except Exception as exc:
            if not self._ready.done():
                self._ready.set_exception(exc)
        finally:
            if connection is not None:
                connection.close()

    def _append_group(self, connection: sqlite3.Connection, group: list[tuple[dict, Future]]) -> None:
        """Commit several concurrent HTTP/TCP uploads with one SQLite fsync.

        Savepoints isolate malformed batches, while successful siblings share the
        outer transaction. Futures are completed only after the group commit, so
        an API success still means the buffered group is durable.
        """
        outcomes: list[tuple[Future, dict | None, Exception | None]] = []
        try:
            connection.execute('BEGIN IMMEDIATE')
            for index, (batch, future) in enumerate(group):
                savepoint = f'append_{index}'
                connection.execute(f'SAVEPOINT {savepoint}')
                try:
                    result = self._append(connection, batch, manage_transaction=False)
                    connection.execute(f'RELEASE SAVEPOINT {savepoint}')
                    outcomes.append((future, result, None))
                except Exception as exc:
                    connection.execute(f'ROLLBACK TO SAVEPOINT {savepoint}')
                    connection.execute(f'RELEASE SAVEPOINT {savepoint}')
                    outcomes.append((future, None, exc))
            connection.commit()
        except Exception as exc:
            connection.rollback()
            for _batch, future in group:
                if not future.done():
                    future.set_exception(exc)
            return
        for future, result, error in outcomes:
            if error is not None:
                future.set_exception(error)
            else:
                future.set_result(result)

    @staticmethod
    def _write_meta(connection: sqlite3.Connection, values: dict) -> None:
        values = {
            'schema_version': SCHEMA_VERSION,
            'status': 'RUNNING',
            **values,
        }
        connection.executemany(
            'INSERT INTO report_meta(meta_key, meta_value) VALUES(?, ?) '
            'ON CONFLICT(meta_key) DO UPDATE SET meta_value=excluded.meta_value',
            [(str(key), str(value)) for key, value in values.items() if value is not None],
        )

    def _append(self, connection: sqlite3.Connection, batch: dict,
                manage_transaction: bool = True) -> dict:
        # upload_batches.batch_id 是服务端幂等边界：客户端超时重试同一批次时直接返回
        # 先前结果，不会在 measurement_records 中重复生成测量点。
        batch_id = str(batch['batch_id'])
        existing = connection.execute(
            'SELECT result_json FROM upload_batches WHERE batch_id=?', (batch_id,)
        ).fetchone()
        if existing:
            result = json.loads(existing['result_json'])
            result['duplicate'] = True
            return result

        status_row = connection.execute(
            "SELECT meta_value FROM report_meta WHERE meta_key='status'"
        ).fetchone()
        if status_row and status_row['meta_value'] != 'RUNNING':
            raise RuntimeError('session report is no longer accepting new batches')

        now_ms = int(time.time() * 1000)
        stream_results = []
        committed_records: dict[int, list[dict]] = {}
        if manage_transaction:
            connection.execute('BEGIN IMMEDIATE')
        for stream in batch.get('streams') or []:
            stream_id = int(stream['stream_id'])
            config_id = int(stream.get('config_id') or 0)
            source_device_id = str(
                stream.get('source_device_id') or batch.get('producer_device_id') or ''
            )
            existing_stream = connection.execute(
                'SELECT config_id, source_device_id, channel_id FROM streams WHERE stream_id=?',
                (stream_id,),
            ).fetchone()
            if existing_stream:
                if int(existing_stream['config_id']) != config_id:
                    raise ValueError(f'stream {stream_id} config_id does not match its existing definition')
                if str(existing_stream['source_device_id']) != source_device_id:
                    raise ValueError(f'stream {stream_id} source_device_id does not match its existing definition')
                if (existing_stream['channel_id'] or None) != (stream.get('channel_id') or None):
                    raise ValueError(f'stream {stream_id} channel_id does not match its existing definition')
            else:
                connection.execute(
                    'INSERT INTO streams(stream_id, config_id, source_device_id, channel_id, '
                    'stream_name, unit, data_type, sample_rate, created_at) '
                    'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    (
                        stream_id, config_id, source_device_id,
                        stream.get('channel_id'), stream.get('stream_name'), stream.get('unit'),
                        stream.get('data_type'), stream.get('sample_rate'), now_ms,
                    ),
                )
            config_snapshot = stream.get('config_snapshot') or {'config_id': config_id}
            connection.execute(
                'INSERT INTO config_snapshots(config_id, config_name, config_json, created_at) '
                'VALUES(?, ?, ?, ?) ON CONFLICT(config_id) DO NOTHING',
                (
                    config_id,
                    str(stream.get('config_name') or f'config-{config_id}'),
                    json.dumps(config_snapshot, ensure_ascii=False, separators=(',', ':')),
                    now_ms,
                ),
            )

            next_seq = int(connection.execute(
                'SELECT COALESCE(MAX(seq), 0) + 1 FROM measurement_records WHERE stream_id=?',
                (stream_id,),
            ).fetchone()[0])
            inserted = []
            for record in stream.get('records') or []:
                producer_seq = record.get('producer_seq')
                source_epoch = int(record.get('source_epoch', batch.get('source_epoch', 1)) or 1)
                if producer_seq is not None:
                    duplicate = connection.execute(
                        'SELECT 1 FROM measurement_records '
                        'WHERE stream_id=? AND source_epoch=? AND producer_seq=?',
                        (stream_id, source_epoch, int(producer_seq)),
                    ).fetchone()
                    if duplicate:
                        continue
                payload, payload_format = _payload_bytes(record.get('payload'))
                collect_time_ms = int(record.get('collect_time_ms') or now_ms)
                receive_time_ms = int(record.get('receive_time_ms') or now_ms)
                computed_crc32 = zlib.crc32(payload)
                if record.get('crc32') is not None and int(record.get('crc32')) != computed_crc32:
                    raise ValueError('record crc32 does not match payload')
                crc32 = computed_crc32
                connection.execute(
                    'INSERT INTO measurement_records('
                    'stream_id, seq, producer_seq, source_epoch, collect_time_ms, receive_time_ms, '
                    'payload, crc32, payload_format) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    (
                        stream_id, next_seq,
                        int(producer_seq) if producer_seq is not None else None,
                        source_epoch, collect_time_ms, receive_time_ms,
                        payload, crc32, payload_format,
                    ),
                )
                inserted.append({
                    'stream_id': stream_id,
                    'seq': next_seq,
                    'producer_seq': int(producer_seq) if producer_seq is not None else None,
                    'source_epoch': source_epoch,
                    'collect_time_ms': collect_time_ms,
                    'receive_time_ms': receive_time_ms,
                    'payload': base64.b64encode(payload).decode('ascii'),
                    'payload_encoding': 'base64',
                    'payload_json': record.get('payload') if payload_format == 'json' else None,
                    'crc32': crc32,
                })
                next_seq += 1
            committed_records[stream_id] = inserted
            stream_results.append({
                'stream_id': stream_id,
                'first_seq': inserted[0]['seq'] if inserted else None,
                'last_seq': inserted[-1]['seq'] if inserted else None,
                'accepted_count': len(inserted),
            })

        accepted_count = sum(item['accepted_count'] for item in stream_results)
        result = {
            'success': True,
            'batch_id': batch_id,
            'duplicate': False,
            'accepted_count': accepted_count,
            'streams': stream_results,
            '_committed_records': committed_records,
        }
        stored_result = {key: value for key, value in result.items() if not key.startswith('_')}
        connection.execute(
            'INSERT INTO upload_batches(batch_id, producer_device_id, received_at, record_count, result_json) '
            'VALUES(?, ?, ?, ?, ?)',
            (
                batch_id, str(batch.get('producer_device_id') or ''), now_ms,
                accepted_count,
                json.dumps(stored_result, ensure_ascii=False, separators=(',', ':')),
            ),
        )
        if manage_transaction:
            connection.commit()
        return result

    def _prepare_seal(self, connection: sqlite3.Connection, version_path: Path,
                      report_version: int, completed_at_ms: int, final_meta: dict) -> dict:
        connection.execute('BEGIN IMMEDIATE')
        self._build_aggregates(connection)
        self._write_meta(connection, {
            'report_version': report_version,
            'completed_at': completed_at_ms,
            'status': 'COMPLETED',
            **final_meta,
        })
        connection.commit()
        connection.execute('PRAGMA wal_checkpoint(TRUNCATE)')
        connection.commit()

        record_count = int(connection.execute('SELECT COUNT(*) FROM measurement_records').fetchone()[0])
        stream_count = int(connection.execute('SELECT COUNT(*) FROM streams').fetchone()[0])
        return {
            'version_path': version_path,
            'report_version': report_version,
            'record_count': record_count,
            'stream_count': stream_count,
        }

    def _finalize_sealed_file(self, version_path: Path, report_version: int,
                              record_count: int, stream_count: int) -> dict:
        wal_path = Path(f'{self.active_path}-wal')
        if wal_path.exists() and wal_path.stat().st_size > 0:
            raise RuntimeError('WAL checkpoint did not fully merge the active report')
        for suffix in ('-wal', '-shm'):
            sidecar = Path(f'{self.active_path}{suffix}')
            if sidecar.exists():
                try:
                    sidecar.unlink()
                except OSError:
                    pass
        # 活动阶段使用 WAL；封存件需要能在只读介质上独立打开，不能再依赖
        # SQLite 创建 -wal/-shm 辅助文件。因此在复制前切回单文件 journal。
        sealed_connection = sqlite3.connect(str(self.active_path), timeout=5.0)
        try:
            journal_mode = sealed_connection.execute('PRAGMA journal_mode=DELETE').fetchone()
            if not journal_mode or str(journal_mode[0]).lower() != 'delete':
                raise RuntimeError('failed to convert sealed report to a standalone SQLite file')
            check = sealed_connection.execute('PRAGMA quick_check').fetchone()
            if not check or check[0] != 'ok':
                raise RuntimeError(f'sealed report integrity check failed: {check}')
        finally:
            sealed_connection.close()
        version_path.parent.mkdir(parents=True, exist_ok=True)
        temporary = version_path.with_suffix(version_path.suffix + '.tmp')
        if temporary.exists():
            temporary.unlink()
        shutil.copy2(self.active_path, temporary)
        os.replace(temporary, version_path)
        sha256 = hashlib.sha256()
        with version_path.open('rb') as report_file:
            for chunk in iter(lambda: report_file.read(1024 * 1024), b''):
                sha256.update(chunk)
        size = version_path.stat().st_size
        try:
            version_path.chmod(0o444)
        except OSError:
            pass
        return {
            'file_path': str(version_path),
            'file_size': size,
            'file_sha256': sha256.hexdigest(),
            'record_count': record_count,
            'stream_count': stream_count,
            'report_version': report_version,
            'schema_version': SCHEMA_VERSION,
        }

    @staticmethod
    def _build_aggregates(connection: sqlite3.Connection) -> None:
        connection.execute('DELETE FROM measurement_aggregates')
        # [min, max, sum, first, last, count]，避免把每个原始值再次堆到内存。
        buckets: dict[tuple[int, int, int], list[float | int]] = {}
        cursor = connection.execute(
            "SELECT stream_id, collect_time_ms, payload, payload_format FROM measurement_records "
            "WHERE payload_format='json' ORDER BY stream_id, seq"
        )
        while True:
            rows = cursor.fetchmany(1000)
            if not rows:
                break
            for row in rows:
                try:
                    payload = json.loads(bytes(row['payload']).decode('utf-8'))
                    if isinstance(payload, dict):
                        value = payload.get('Value', payload.get('value'))
                    else:
                        value = payload if isinstance(payload, (int, float)) else None
                    value = float(value)
                except (TypeError, ValueError, UnicodeDecodeError, json.JSONDecodeError):
                    continue
                for seconds in (1, 60, 600):
                    width = seconds * 1000
                    bucket_time = (int(row['collect_time_ms']) // width) * width
                    key = (int(row['stream_id']), seconds, bucket_time)
                    aggregate = buckets.get(key)
                    if aggregate is None:
                        buckets[key] = [value, value, value, value, value, 1]
                    else:
                        aggregate[0] = min(float(aggregate[0]), value)
                        aggregate[1] = max(float(aggregate[1]), value)
                        aggregate[2] = float(aggregate[2]) + value
                        aggregate[4] = value
                        aggregate[5] = int(aggregate[5]) + 1
        connection.executemany(
            'INSERT INTO measurement_aggregates('
            'stream_id, interval_seconds, bucket_time_ms, min_value, max_value, avg_value, '
            'first_value, last_value, sample_count) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [
                (stream_id, seconds, bucket_time, values[0], values[1],
                 float(values[2]) / int(values[5]), values[3], values[4], values[5])
                for (stream_id, seconds, bucket_time), values in buckets.items()
            ],
        )
