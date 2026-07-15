from __future__ import annotations

import os
import shutil
import sqlite3
import threading
from datetime import datetime, timezone
from pathlib import Path

from flask import current_app

from .redis_hot_cache import hot_cache
from .session_management_cache import session_management_cache
from .session_writer import SCHEMA_VERSION, SessionSqliteWriter, serialize_record
from .distributed_write_queue import (
    DistributedWriteQueue,
    is_writer_process,
    write_queue_enabled,
)


class SessionDataStore:
    """服务端会话 SQLite 的门面，并在提交后衔接 Redis 热缓存。

    修改时间：2026-07-14  修改原因：补充正式数据源与缓存回退的阅读说明。
    每个 MonitorMeasurementSession 对应独立目录和 report.sqlite。写操作由
    SessionSqliteWriter 串行执行；读取优先命中 Redis 连续区间，未命中、过期或断档时
    回退 SQLite。Redis 从来不是唯一数据源，MySQL 也不保存这些高频原始点。
    """
    def __init__(self, root_dir: str | os.PathLike):
        self.root_dir = Path(root_dir).resolve()
        self._writers: dict[int, SessionSqliteWriter] = {}
        self._session_dirs: dict[int, Path] = {}
        self._lock = threading.RLock()

    @staticmethod
    def _month_name(value=None) -> str:
        if isinstance(value, (int, float)):
            # Storage metadata uses epoch milliseconds.
            value = datetime.fromtimestamp(float(value) / 1000, tz=timezone.utc)
        elif isinstance(value, str):
            try:
                value = datetime.fromisoformat(value.replace('Z', '+00:00'))
            except ValueError:
                value = None
        if not isinstance(value, datetime):
            value = datetime.now(timezone.utc)
        return value.strftime('%Y%m')

    def _find_existing_session_dir(self, session_id: int) -> Path | None:
        name = f'session_{int(session_id)}'
        # Keep reports produced before monthly partitioning readable.
        legacy = self.root_dir / name
        if legacy.exists():
            return legacy
        candidates = sorted(self.root_dir.glob(f'[0-9][0-9][0-9][0-9][0-9][0-9]/{name}'))
        return candidates[0] if candidates else None

    def session_dir(self, session_id: int, created_at=None) -> Path:
        session_id = int(session_id)
        with self._lock:
            cached = self._session_dirs.get(session_id)
            if cached is not None:
                return cached
            existing = self._find_existing_session_dir(session_id)
            result = existing or self.root_dir / self._month_name(created_at) / f'session_{session_id}'
            self._session_dirs[session_id] = result
            return result

    def active_path(self, session_id: int, created_at=None) -> Path:
        return self.session_dir(session_id, created_at) / 'active' / 'report.sqlite'

    def version_path(self, session_id: int, report_version: int) -> Path:
        return self.session_dir(session_id) / 'versions' / f'report_v{int(report_version)}.sqlite'

    def ensure_session(
        self, session_id: int, meta: dict | None = None
    ) -> SessionSqliteWriter | None:
        if write_queue_enabled() and not is_writer_process():
            DistributedWriteQueue().submit('initialize', session_id, {'meta': meta or {}})
            # Production callers only require durable initialization. Returning
            # None avoids creating a second writer in the ingress process.
            return None
        return self._ensure_session_local(session_id, meta)

    def _ensure_session_local(
        self, session_id: int, meta: dict | None = None
    ) -> SessionSqliteWriter:
        created_writer = False
        with self._lock:
            writer = self._writers.get(int(session_id))
            if writer is None or not writer.is_alive:
                created_at = (meta or {}).get('start_time_ms') or (meta or {}).get('created_at')
                writer = SessionSqliteWriter(
                    int(session_id),
                    self.active_path(session_id, created_at),
                    meta,
                    group_commit_size=int(current_app.config.get(
                        'MEASUREMENT_SQLITE_GROUP_COMMIT_SIZE', 100
                    )),
                    group_commit_wait_ms=int(current_app.config.get(
                        'MEASUREMENT_SQLITE_GROUP_COMMIT_WAIT_MS', 20
                    )),
                )
                self._writers[int(session_id)] = writer
                created_writer = True
        # Creation is part of starting a measurement, so callers must not receive
        # success before the database file and schema are durable.
        writer.wait_ready()
        if created_writer:
            try:
                # A restarted worker rebuilds a missing Redis object from SQLite;
                # normal appends avoid extra management-cache reads/writes here.
                session_management_cache.initialize(
                    session_id, self.record_count(session_id)
                )
            except Exception:
                # Redis management metadata accelerates dashboards but must never
                # make the session SQLite unavailable.
                pass
        return writer

    def append_batch(self, session_id: int, batch: dict, meta: dict | None = None) -> dict:
        if write_queue_enabled() and not is_writer_process():
            return DistributedWriteQueue().submit(
                'append', session_id, {'batch': batch, 'meta': meta or {}}
            )
        return self._append_batch_local(session_id, batch, meta)

    def _append_batch_local(
        self, session_id: int, batch: dict, meta: dict | None = None
    ) -> dict:
        # 修改时间：2026-07-14  修改原因：强调“SQLite 先提交、Redis 后追加”的顺序。
        # writer.append 返回时 SQLite 事务已 commit；只有非重复批次的已提交 records
        # 才会追加到 RedisHotCache。即使 Redis 写失败，result 仍代表正式数据已保存。
        writer = self._ensure_session_local(session_id, meta)
        result = writer.append(batch)
        committed = result.pop('_committed_records', {})
        if not result.get('duplicate'):
            try:
                session_management_cache.increment(
                    session_id, int(result.get('accepted_count') or 0)
                )
            except Exception:
                pass
            for stream_id, records in committed.items():
                hot_cache.append_batch(session_id, int(stream_id), records)
        return result

    def read_after(self, session_id: int, stream_id: int, after_seq: int,
                   limit: int, max_bytes: int, prefer_cache: bool = True) -> tuple[list[dict], str]:
        # 实时轮询优先读最近 30~60 秒 Redis；如果请求序号在缓存中不连续，立即回退
        # 只读 SQLite，保证调用方得到连续、可追溯的正式记录。
        if prefer_cache:
            cached = hot_cache.read_after(session_id, stream_id, after_seq, limit, max_bytes)
            if cached is not None:
                return cached, 'redis'
        path = self._read_path(session_id)
        if not path.exists():
            return [], 'sqlite'
        uri = f'file:{path}?mode=ro'
        connection = sqlite3.connect(uri, uri=True, timeout=5.0)
        connection.row_factory = sqlite3.Row
        try:
            rows = connection.execute(
                'SELECT stream_id, seq, producer_seq, source_epoch, collect_time_ms, '
                'receive_time_ms, payload, crc32, payload_format '
                'FROM measurement_records WHERE stream_id=? AND seq>? ORDER BY seq LIMIT ?',
                (int(stream_id), int(after_seq), max(1, int(limit))),
            ).fetchall()
            result = []
            size = 0
            import json
            for row in rows:
                item = serialize_record(row)
                item_size = len(json.dumps(item, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
                if result and size + item_size > max_bytes:
                    break
                if not result and item_size > max_bytes:
                    break
                result.append(item)
                size += item_size
            return result, 'sqlite'
        finally:
            connection.close()

    def get_stream_range(self, session_id: int, stream_id: int) -> tuple[int | None, int | None]:
        path = self._read_path(session_id)
        if not path.exists():
            return None, None
        connection = sqlite3.connect(f'file:{path}?mode=ro', uri=True, timeout=5.0)
        try:
            row = connection.execute(
                'SELECT MIN(seq), MAX(seq) FROM measurement_records WHERE stream_id=?',
                (int(stream_id),),
            ).fetchone()
            return (int(row[0]) if row and row[0] is not None else None,
                    int(row[1]) if row and row[1] is not None else None)
        finally:
            connection.close()

    def get_batch_result(self, session_id: int, batch_id: str) -> dict | None:
        path = self._read_path(session_id)
        if not path.exists():
            return None
        import json
        connection = sqlite3.connect(f'file:{path}?mode=ro', uri=True, timeout=5.0)
        try:
            row = connection.execute(
                'SELECT result_json FROM upload_batches WHERE batch_id=?',
                (str(batch_id),),
            ).fetchone()
            return json.loads(row[0]) if row else None
        finally:
            connection.close()

    def quick_check(self, session_id: int) -> bool:
        path = self.active_path(session_id)
        if not path.exists():
            return False
        connection = sqlite3.connect(str(path), timeout=5.0)
        try:
            row = connection.execute('PRAGMA quick_check').fetchone()
            return bool(row and row[0] == 'ok')
        finally:
            connection.close()

    def record_count(self, session_id: int) -> int:
        path = self._read_path(session_id)
        if not path.exists():
            return 0
        connection = sqlite3.connect(f'file:{path}?mode=ro', uri=True, timeout=5.0)
        try:
            row = connection.execute('SELECT COUNT(*) FROM measurement_records').fetchone()
            return int(row[0]) if row else 0
        finally:
            connection.close()

    def list_streams(self, session_id: int) -> list[dict]:
        path = self._read_path(session_id)
        if not path.exists():
            return []
        connection = sqlite3.connect(f'file:{path}?mode=ro', uri=True, timeout=5.0)
        connection.row_factory = sqlite3.Row
        try:
            return [dict(row) for row in connection.execute('SELECT * FROM streams ORDER BY stream_id')]
        finally:
            connection.close()

    def seal_report(self, session_id: int, report_version: int, completed_at_ms: int,
                    final_meta: dict | None = None) -> dict:
        if write_queue_enabled() and not is_writer_process():
            return DistributedWriteQueue().submit(
                'seal',
                session_id,
                {
                    'report_version': int(report_version),
                    'completed_at_ms': int(completed_at_ms),
                    'final_meta': final_meta or {},
                },
                timeout=int(current_app.config.get(
                    'MEASUREMENT_WRITE_SEAL_TIMEOUT_SECONDS', 300
                )),
            )
        return self._seal_report_local(
            session_id, report_version, completed_at_ms, final_meta
        )

    def _seal_report_local(
        self, session_id: int, report_version: int, completed_at_ms: int,
        final_meta: dict | None = None,
    ) -> dict:
        # 保存报告时让 writer 停止接收新批次、checkpoint WAL、生成只读版本文件，
        # 然后清理该会话各 stream 的 Redis 热缓存。文件索引由上层写入 MySQL。
        writer = self._ensure_session_local(session_id, {'session_id': session_id})
        stream_ids = [row['stream_id'] for row in self.list_streams(session_id)]
        result = writer.seal(
            self.version_path(session_id, report_version),
            report_version,
            completed_at_ms,
            final_meta,
        )
        with self._lock:
            self._writers.pop(int(session_id), None)
        hot_cache.clear_session(session_id, stream_ids)
        session_management_cache.clear(session_id)
        return result

    def discard(self, session_id: int) -> None:
        if write_queue_enabled() and not is_writer_process():
            DistributedWriteQueue().submit('discard', session_id, {})
            return
        self._discard_local(session_id)

    def _discard_local(self, session_id: int) -> None:
        with self._lock:
            writer = self._writers.pop(int(session_id), None)
        if writer is not None:
            writer.close()
        shutil.rmtree(self.session_dir(session_id), ignore_errors=True)
        session_management_cache.clear(session_id)
        with self._lock:
            self._session_dirs.pop(int(session_id), None)

    def has_session(self, session_id: int) -> bool:
        return self.active_path(session_id).exists() or self._read_path(session_id).exists()

    def _read_path(self, session_id: int) -> Path:
        active = self.active_path(session_id)
        with self._lock:
            writer = self._writers.get(int(session_id))
        if active.exists() and writer is not None and writer.is_alive:
            return active
        versions = self.session_dir(session_id) / 'versions'
        candidates = sorted(versions.glob('report_v*.sqlite')) if versions.exists() else []
        return candidates[-1] if candidates else active


_stores: dict[str, SessionDataStore] = {}
_stores_lock = threading.Lock()


def get_session_data_store() -> SessionDataStore:
    root = Path(current_app.config['MEASUREMENT_REPORT_DIR']).resolve()
    key = str(root)
    with _stores_lock:
        store = _stores.get(key)
        if store is None:
            root.mkdir(parents=True, exist_ok=True)
            store = SessionDataStore(root)
            _stores[key] = store
        return store
