from __future__ import annotations

import logging
import threading
import time
from typing import Iterable

import redis
from flask import current_app, has_app_context
from redis_support import get_redis_client


_cond = threading.Condition()
_admin_revision = 0
_user_revisions: dict[int, int] = {}


def _redis_client():
    if not has_app_context():
        return None
    url = (current_app.config.get('REDIS_URL') or '').strip()
    if not url:
        return None
    return get_redis_client(
        url,
        profile='dashboard-pubsub',
        socket_timeout=30,
        max_connections=int(current_app.config.get('REDIS_MAX_CONNECTIONS', 500)),
    )


def _revision_key(user_id: int | None = None) -> str:
    return 'lt:dashboard:revision:admin' if user_id is None else f'lt:dashboard:revision:user:{int(user_id)}'


def _channel(user_id: int | None = None) -> str:
    return 'lt:dashboard:events:admin' if user_id is None else f'lt:dashboard:events:user:{int(user_id)}'


def notify_dashboard_users(user_ids: Iterable[int] | None = None) -> None:
    """Publish revision changes across every web worker through Redis."""
    global _admin_revision
    unique_ids = {int(x) for x in (user_ids or []) if x is not None}
    try:
        from dashboard.monitor_snapshot_cache import clear_monitor_snapshot_cache

        clear_monitor_snapshot_cache(unique_ids)
    except Exception as exc:
        logging.getLogger(__name__).debug('clear monitor snapshot cache skipped: %s', exc)

    client = _redis_client()
    if client is not None:
        try:
            pipe = client.pipeline(transaction=True)
            pipe.incr(_revision_key())
            pipe.publish(_channel(), 'changed')
            for uid in unique_ids:
                pipe.incr(_revision_key(uid))
                pipe.publish(_channel(uid), 'changed')
            pipe.execute()
            return
        except redis.RedisError:
            logging.getLogger(__name__).exception('Redis dashboard notification failed')

    with _cond:
        _admin_revision += 1
        for uid in unique_ids:
            _user_revisions[uid] = _user_revisions.get(uid, 0) + 1
        _cond.notify_all()


def _get_revision(user_id: int | None = None) -> int:
    client = _redis_client()
    if client is not None:
        try:
            return int(client.get(_revision_key(user_id)) or 0)
        except redis.RedisError:
            logging.getLogger(__name__).exception('Redis dashboard revision read failed')
    with _cond:
        return _admin_revision if user_id is None else _user_revisions.get(int(user_id), 0)


def get_admin_revision() -> int:
    return _get_revision()


def get_user_revision(user_id: int) -> int:
    return _get_revision(int(user_id))


def _wait_for_update(last_revision: int, timeout_sec: float, user_id: int | None = None) -> int:
    current = _get_revision(user_id)
    if current > last_revision:
        return current
    client = _redis_client()
    if client is not None:
        pubsub = client.pubsub(ignore_subscribe_messages=True)
        try:
            pubsub.subscribe(_channel(user_id))
            # Close the subscribe/read race by checking the revision again.
            current = _get_revision(user_id)
            if current > last_revision:
                return current
            deadline = time.monotonic() + max(0.0, timeout_sec)
            while time.monotonic() < deadline:
                remaining = deadline - time.monotonic()
                message = pubsub.get_message(timeout=min(1.0, remaining))
                if message is not None:
                    return _get_revision(user_id)
            return _get_revision(user_id)
        except redis.RedisError:
            logging.getLogger(__name__).exception('Redis dashboard wait failed')
        finally:
            pubsub.close()
    with _cond:
        current = _admin_revision if user_id is None else _user_revisions.get(int(user_id), 0)
        if current <= last_revision:
            _cond.wait(timeout=timeout_sec)
        return _admin_revision if user_id is None else _user_revisions.get(int(user_id), 0)


def wait_for_admin_update(last_revision: int, timeout_sec: float = 25.0) -> int:
    return _wait_for_update(last_revision, timeout_sec)


def wait_for_user_update(user_id: int, last_revision: int, timeout_sec: float = 25.0) -> int:
    return _wait_for_update(last_revision, timeout_sec, int(user_id))
