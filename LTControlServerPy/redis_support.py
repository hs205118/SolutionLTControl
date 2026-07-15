from __future__ import annotations

import threading

import redis


_clients: dict[tuple[str, str, int, int], redis.Redis] = {}
_lock = threading.Lock()


def get_redis_client(
    url: str,
    *,
    profile: str = 'default',
    socket_timeout: int = 5,
    max_connections: int = 500,
) -> redis.Redis:
    """Return one connection-pooled Redis client per process and workload.

    Profiles keep long blocking queue/SSE connections from inheriting the short
    timeout used by ordinary atomic coordination operations.
    """
    normalized = str(url or '').strip()
    if not normalized:
        raise ValueError('Redis URL is empty')
    key = (normalized, profile, int(socket_timeout), int(max_connections))
    with _lock:
        client = _clients.get(key)
        if client is None:
            client = redis.Redis.from_url(
                normalized,
                decode_responses=True,
                socket_connect_timeout=3,
                socket_timeout=max(1, int(socket_timeout)),
                health_check_interval=30,
                max_connections=max(10, int(max_connections)),
            )
            _clients[key] = client
        return client

