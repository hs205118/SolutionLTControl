from __future__ import annotations

import json
import threading
import time

from flask import current_app

try:
    import redis
except Exception:  # pragma: no cover - Redis is optional in local/test environments
    redis = None


class RedisHotCache:
    """Short-lived stream cache. SQLite remains the source of truth."""

    def __init__(self):
        self._client = None
        self._memory: dict[str, tuple[float, dict]] = {}
        self._lock = threading.Lock()

    @staticmethod
    def _key(session_id: int, stream_id: int) -> str:
        return f'realtime:{int(session_id)}:{int(stream_id)}'

    def _ttl(self) -> int:
        return max(30, min(60, int(current_app.config.get('MEASUREMENT_HOT_CACHE_TTL_SECONDS', 60))))

    def _redis(self):
        url = (current_app.config.get('REDIS_URL') or '').strip()
        if not url or redis is None:
            return None
        if self._client is None:
            self._client = redis.Redis.from_url(url, decode_responses=True)
        return self._client

    def append_batch(self, session_id: int, stream_id: int, records: list[dict]) -> bool:
        if not records:
            return True
        key = self._key(session_id, stream_id)
        now_ms = int(time.time() * 1000)
        try:
            payload = self._get(key) or {'batches': []}
            batches = list(payload.get('batches') or [])
            batches.append({
                'first_seq': records[0]['seq'],
                'last_seq': records[-1]['seq'],
                'record_count': len(records),
                'created_at_ms': now_ms,
                'records': records,
            })
            cutoff = now_ms - self._ttl() * 1000
            batches = [b for b in batches if int(b.get('created_at_ms') or 0) >= cutoff]
            self._set(key, {'batches': batches})
            return True
        except Exception:
            # Cache failure must never turn a committed SQLite batch into a failed upload.
            return False

    def read_after(self, session_id: int, stream_id: int, after_seq: int,
                   limit: int, max_bytes: int) -> list[dict] | None:
        try:
            payload = self._get(self._key(session_id, stream_id))
        except Exception:
            return None
        batches = list((payload or {}).get('batches') or [])
        records = [
            record
            for batch in batches
            for record in (batch.get('records') or [])
            if int(record.get('seq') or 0) > int(after_seq)
        ]
        records.sort(key=lambda item: int(item.get('seq') or 0))
        if not records or int(records[0].get('seq') or 0) != int(after_seq) + 1:
            return None
        result = []
        size = 0
        for record in records:
            encoded_size = len(json.dumps(record, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
            if result and (len(result) >= limit or size + encoded_size > max_bytes):
                break
            if not result and encoded_size > max_bytes:
                break
            result.append(record)
            size += encoded_size
        return result

    def clear_session(self, session_id: int, stream_ids: list[int]) -> None:
        for stream_id in stream_ids:
            key = self._key(session_id, stream_id)
            try:
                client = self._redis()
                if client is not None:
                    client.delete(key)
                else:
                    with self._lock:
                        self._memory.pop(key, None)
            except Exception:
                pass

    def _get(self, key: str):
        client = self._redis()
        if client is not None:
            raw = client.get(key)
            return json.loads(raw) if raw else None
        with self._lock:
            item = self._memory.get(key)
            if not item:
                return None
            expires_at, value = item
            if time.time() >= expires_at:
                self._memory.pop(key, None)
                return None
            return json.loads(json.dumps(value))

    def _set(self, key: str, value: dict):
        ttl = self._ttl()
        client = self._redis()
        if client is not None:
            client.setex(key, ttl, json.dumps(value, ensure_ascii=False, separators=(',', ':')))
            return
        with self._lock:
            self._memory[key] = (time.time() + ttl, json.loads(json.dumps(value)))


hot_cache = RedisHotCache()
