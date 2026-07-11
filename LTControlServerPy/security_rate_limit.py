"""Small, bounded failure limiter for authentication endpoints.

The limiter deliberately tracks failures only and evicts expired keys, so successful
users are not penalized and a long-running process cannot grow the maps forever.
"""
from __future__ import annotations

import threading
import time
from collections import deque
from typing import Hashable


class FailureLimiter:
    def __init__(self, limit: int, window_seconds: int, block_seconds: int, max_keys: int = 10000):
        self.limit = limit
        self.window_seconds = window_seconds
        self.block_seconds = block_seconds
        self.max_keys = max_keys
        self._failures: dict[Hashable, deque[float]] = {}
        self._blocked_until: dict[Hashable, float] = {}
        self._lock = threading.Lock()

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

    def retry_after(self, key: Hashable) -> int:
        now = time.monotonic()
        with self._lock:
            self._prune(now)
            until = self._blocked_until.get(key, 0)
            return max(0, int(until - now + 0.999))

    def record_failure(self, key: Hashable) -> None:
        now = time.monotonic()
        with self._lock:
            self._prune(now)
            failures = self._failures.setdefault(key, deque())
            failures.append(now)
            if len(failures) >= self.limit:
                self._blocked_until[key] = now + self.block_seconds
                failures.clear()

    def clear(self, key: Hashable) -> None:
        with self._lock:
            self._failures.pop(key, None)
            self._blocked_until.pop(key, None)


login_attempts = FailureLimiter(limit=8, window_seconds=600, block_seconds=900)
verification_attempts = FailureLimiter(limit=5, window_seconds=600, block_seconds=900)
