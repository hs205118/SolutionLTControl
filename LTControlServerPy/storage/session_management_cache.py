from __future__ import annotations

import json
import threading
import time

from flask import current_app

try:
    import redis
except Exception:  # pragma: no cover - Redis is optional in tests
    redis = None


class SessionManagementCache:
    """A small, long-lived management object for each active measurement test.

    The real-time packet cache intentionally expires packets after about one minute.
    Cumulative counters must not use that moving window, otherwise the dashboard can
    visibly count backwards.  This object contains management metadata only, never
    raw measurement packets.  It is removed when a report is sealed or discarded;
    the TTL is solely an orphan safeguard for abnormal disconnects/process failures.
    """

    def __init__(self):
        self._client = None
        self._client_url = None
        self._memory: dict[str, tuple[float, dict]] = {}
        self._lock = threading.Lock()

    @staticmethod
    def _key(session_id: int) -> str:
        return f'ltcontrol:measurement:session:{int(session_id)}:management'

    def _ttl(self) -> int:
        configured = int(current_app.config.get(
            'MEASUREMENT_MANAGEMENT_TTL_SECONDS', 365 * 24 * 60 * 60
        ))
        return max(60, min(configured, 365 * 24 * 60 * 60))

    def _redis(self):
        url = (current_app.config.get('REDIS_URL') or '').strip()
        if not url or redis is None:
            return None
        if self._client is None or self._client_url != url:
            candidate = redis.Redis.from_url(
                url,
                decode_responses=True,
                socket_connect_timeout=2,
                socket_timeout=2,
                health_check_interval=30,
            )
            try:
                candidate.ping()
            except redis.RedisError:
                if current_app.config.get('DISTRIBUTED_COORDINATION_REQUIRED'):
                    raise
                return None
            self._client = candidate
            self._client_url = url
        return self._client

    def initialize(self, session_id: int, initial_count: int = 0) -> dict:
        key = self._key(session_id)
        now_ms = int(time.time() * 1000)
        client = self._redis()
        if client is not None:
            pipe = client.pipeline()
            pipe.hsetnx(key, 'record_count', max(0, int(initial_count)))
            pipe.hsetnx(key, 'received_count', max(0, int(initial_count)))
            pipe.hsetnx(key, 'rejected_count', 0)
            pipe.hsetnx(key, 'failed_count', 0)
            pipe.hsetnx(key, 'abnormal_count', 0)
            pipe.hsetnx(key, 'created_at_ms', now_ms)
            pipe.hset(key, mapping={'session_id': int(session_id), 'updated_at_ms': now_ms})
            pipe.expire(key, self._ttl())
            pipe.execute()
            return self.get(session_id) or {'record_count': max(0, int(initial_count))}
        with self._lock:
            existing = self._memory.get(key)
            payload = dict(existing[1]) if existing and existing[0] > time.time() else {
                'session_id': int(session_id),
                'record_count': max(0, int(initial_count)),
                'received_count': max(0, int(initial_count)),
                'rejected_count': 0,
                'failed_count': 0,
                'abnormal_count': 0,
                'created_at_ms': now_ms,
            }
            payload['updated_at_ms'] = now_ms
            self._memory[key] = (time.time() + self._ttl(), payload)
            return dict(payload)

    def record_outcome(
        self,
        session_id: int,
        *,
        received: int = 0,
        rejected: int = 0,
        failed: int = 0,
        abnormal: int = 0,
    ) -> dict:
        """Record non-payload counters for one active test.

        ``record_count`` remains the authoritative accepted/committed count and is
        incremented only by the SQLite append path.  These counters describe what
        reached the server but was rejected, failed to persist, or was malformed.
        """
        increments = {
            'received_count': max(0, int(received or 0)),
            'rejected_count': max(0, int(rejected or 0)),
            'failed_count': max(0, int(failed or 0)),
            'abnormal_count': max(0, int(abnormal or 0)),
        }
        key = self._key(session_id)
        now_ms = int(time.time() * 1000)
        client = self._redis()
        if client is not None:
            pipe = client.pipeline()
            pipe.hsetnx(key, 'session_id', int(session_id))
            pipe.hsetnx(key, 'record_count', 0)
            pipe.hsetnx(key, 'created_at_ms', now_ms)
            for field, count in increments.items():
                pipe.hincrby(key, field, count)
            pipe.hset(key, 'updated_at_ms', now_ms)
            pipe.expire(key, self._ttl())
            pipe.execute()
            return self.get(session_id) or {}
        with self._lock:
            existing = self._memory.get(key)
            payload = dict(existing[1]) if existing and existing[0] > time.time() else {
                'session_id': int(session_id),
                'record_count': 0,
                'received_count': 0,
                'rejected_count': 0,
                'failed_count': 0,
                'abnormal_count': 0,
                'created_at_ms': now_ms,
            }
            for field, count in increments.items():
                payload[field] = int(payload.get(field) or 0) + count
            payload['updated_at_ms'] = now_ms
            self._memory[key] = (time.time() + self._ttl(), payload)
            return dict(payload)

    def increment(self, session_id: int, accepted_count: int) -> dict:
        count = max(0, int(accepted_count or 0))
        key = self._key(session_id)
        now_ms = int(time.time() * 1000)
        client = self._redis()
        if client is not None:
            pipe = client.pipeline()
            pipe.hsetnx(key, 'session_id', int(session_id))
            pipe.hsetnx(key, 'created_at_ms', now_ms)
            pipe.hincrby(key, 'record_count', count)
            pipe.hset(key, 'updated_at_ms', now_ms)
            pipe.expire(key, self._ttl())
            results = pipe.execute()
            return {
                'session_id': int(session_id),
                'record_count': int(results[2] or 0),
                'updated_at_ms': now_ms,
            }
        with self._lock:
            existing = self._memory.get(key)
            payload = dict(existing[1]) if existing and existing[0] > time.time() else {
                'session_id': int(session_id),
                'record_count': 0,
                'created_at_ms': now_ms,
            }
            payload['record_count'] = int(payload.get('record_count') or 0) + count
            payload['updated_at_ms'] = now_ms
            self._memory[key] = (time.time() + self._ttl(), payload)
            return dict(payload)

    def get(self, session_id: int) -> dict | None:
        key = self._key(session_id)
        client = self._redis()
        if client is not None:
            values = client.hgetall(key)
            if not values:
                return None
            return {
                'session_id': int(values.get('session_id') or session_id),
                'record_count': int(values.get('record_count') or 0),
                'received_count': int(values.get('received_count') or values.get('record_count') or 0),
                'rejected_count': int(values.get('rejected_count') or 0),
                'failed_count': int(values.get('failed_count') or 0),
                'abnormal_count': int(values.get('abnormal_count') or 0),
                'created_at_ms': int(values.get('created_at_ms') or 0),
                'updated_at_ms': int(values.get('updated_at_ms') or 0),
            }
        with self._lock:
            existing = self._memory.get(key)
            if not existing:
                return None
            expires_at, payload = existing
            if expires_at <= time.time():
                self._memory.pop(key, None)
                return None
            return json.loads(json.dumps(payload))

    def clear(self, session_id: int) -> None:
        key = self._key(session_id)
        try:
            client = self._redis()
            if client is not None:
                client.delete(key)
                return
        except Exception:
            return
        with self._lock:
            self._memory.pop(key, None)


session_management_cache = SessionManagementCache()
