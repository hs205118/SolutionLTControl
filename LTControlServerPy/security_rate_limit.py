"""Cross-process failure limiting for authentication endpoints."""
from __future__ import annotations

import hashlib
import json
import logging
import threading
import time
import uuid
from collections import deque
from typing import Hashable

import redis
from flask import current_app, has_app_context

from redis_support import get_redis_client


class FailureLimiter:
    """Use Redis atomically when configured, with a bounded local fallback."""

    _record_script = """
    local now = tonumber(ARGV[1])
    local cutoff = now - tonumber(ARGV[2])
    redis.call('ZREMRANGEBYSCORE', KEYS[1], '-inf', cutoff)
    redis.call('ZADD', KEYS[1], now, ARGV[5])
    redis.call('EXPIRE', KEYS[1], tonumber(ARGV[3]))
    local count = redis.call('ZCARD', KEYS[1])
    if count >= tonumber(ARGV[4]) then
      redis.call('SET', KEYS[2], '1', 'EX', tonumber(ARGV[6]))
      redis.call('DEL', KEYS[1])
      return 1
    end
    return 0
    """

    def __init__(
        self,
        limit: int,
        window_seconds: int,
        block_seconds: int,
        max_keys: int = 10000,
        *,
        namespace: str = 'auth',
    ):
        self.limit = limit
        self.window_seconds = window_seconds
        self.block_seconds = block_seconds
        self.max_keys = max_keys
        self.namespace = namespace
        self._failures: dict[Hashable, deque[float]] = {}
        self._blocked_until: dict[Hashable, float] = {}
        self._lock = threading.Lock()
        self._redis_warning_at = 0.0

    def _redis(self):
        if not has_app_context():
            return None
        url = (current_app.config.get('REDIS_URL') or '').strip()
        if not url:
            return None
        return get_redis_client(
            url,
            profile='auth-rate-limit',
            socket_timeout=2,
            max_connections=int(current_app.config.get('REDIS_MAX_CONNECTIONS', 500)),
        )

    def _redis_keys(self, key: Hashable) -> tuple[str, str]:
        encoded = json.dumps(key, ensure_ascii=False, sort_keys=True, default=str)
        digest = hashlib.sha256(encoded.encode('utf-8')).hexdigest()
        prefix = f'lt:security:failures:{self.namespace}:{digest}'
        return prefix, f'{prefix}:blocked'

    def _on_redis_failure(self, exc: redis.RedisError) -> bool:
        """Return True when requests must fail closed instead of using local state."""
        now = time.monotonic()
        if now - self._redis_warning_at >= 30:
            logging.getLogger(__name__).warning(
                'Authentication Redis limiter unavailable; applying configured fallback: %s',
                exc,
            )
            self._redis_warning_at = now
        return self._fail_closed()

    @staticmethod
    def _fail_closed() -> bool:
        if not has_app_context() or not current_app.config.get('DISTRIBUTED_COORDINATION_REQUIRED'):
            return False
        return str(
            current_app.config.get('AUTH_RATE_LIMIT_REDIS_FAILURE_MODE', 'block')
        ).lower() != 'local'

    def _prune(self, now: float) -> None:
        cutoff = now - self.window_seconds
        for key in list(self._failures):
            failures = self._failures[key]
            while failures and failures[0] <= cutoff:
                failures.popleft()
            if not failures:
                self._failures.pop(key, None)
        for key, until in list(self._blocked_until.items()):
            if until <= now:
                self._blocked_until.pop(key, None)
        while len(self._failures) > self.max_keys:
            self._failures.pop(next(iter(self._failures)))

    def _local_retry_after(self, key: Hashable) -> int:
        now = time.monotonic()
        with self._lock:
            self._prune(now)
            until = self._blocked_until.get(key, 0)
            return max(0, int(until - now + 0.999))

    def retry_after(self, key: Hashable) -> int:
        client = self._redis()
        if client is not None:
            _, blocked_key = self._redis_keys(key)
            try:
                return max(0, int(client.ttl(blocked_key)))
            except redis.RedisError as exc:
                if self._on_redis_failure(exc):
                    return self.block_seconds
        elif self._fail_closed():
            return self.block_seconds
        return self._local_retry_after(key)

    def _local_record_failure(self, key: Hashable) -> None:
        now = time.monotonic()
        with self._lock:
            self._prune(now)
            failures = self._failures.setdefault(key, deque())
            failures.append(now)
            if len(failures) >= self.limit:
                self._blocked_until[key] = now + self.block_seconds
                failures.clear()

    def record_failure(self, key: Hashable) -> None:
        client = self._redis()
        if client is not None:
            failures_key, blocked_key = self._redis_keys(key)
            now_ms = int(time.time() * 1000)
            try:
                client.eval(
                    self._record_script,
                    2,
                    failures_key,
                    blocked_key,
                    now_ms,
                    self.window_seconds * 1000,
                    self.window_seconds,
                    self.limit,
                    f'{now_ms}-{uuid.uuid4().hex}',
                    self.block_seconds,
                )
                return
            except redis.RedisError as exc:
                if self._on_redis_failure(exc):
                    return
        elif self._fail_closed():
            return
        self._local_record_failure(key)

    def clear(self, key: Hashable) -> None:
        client = self._redis()
        if client is not None:
            try:
                client.delete(*self._redis_keys(key))
            except redis.RedisError as exc:
                self._on_redis_failure(exc)
        with self._lock:
            self._failures.pop(key, None)
            self._blocked_until.pop(key, None)


login_attempts = FailureLimiter(
    limit=8, window_seconds=600, block_seconds=900, namespace='login'
)
verification_attempts = FailureLimiter(
    limit=5, window_seconds=600, block_seconds=900, namespace='verification'
)
