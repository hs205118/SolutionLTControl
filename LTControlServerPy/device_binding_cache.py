"""Short-lived cache for the user ids notified by high-frequency device writes."""
from __future__ import annotations

import json
import threading
import time

import redis
from flask import current_app, has_app_context
from sqlalchemy import event
from sqlalchemy.orm import Session

from models.device import DeviceBinding
from redis_support import get_redis_client


_local_cache: dict[int, tuple[float, list[int]]] = {}
_local_lock = threading.Lock()
_events_registered = False


def _cache_key(device_id: int) -> str:
    return f'lt:device-binding-users:{int(device_id)}'


def _redis_client():
    if not has_app_context():
        return None
    url = (current_app.config.get('REDIS_URL') or '').strip()
    if not url:
        return None
    return get_redis_client(
        url,
        profile='device-binding-cache',
        socket_timeout=2,
        max_connections=int(current_app.config.get('REDIS_MAX_CONNECTIONS', 500)),
    )


def get_device_binding_user_ids(device_id: int) -> list[int]:
    device_id = int(device_id)
    ttl = max(1, int(current_app.config.get('DEVICE_BINDING_CACHE_TTL_SECONDS', 60)))
    client = _redis_client()
    if client is not None:
        try:
            cached = client.get(_cache_key(device_id))
            if cached is not None:
                return [int(value) for value in json.loads(cached)]
        except (redis.RedisError, ValueError, TypeError):
            current_app.logger.warning(
                'Device binding Redis cache read failed device_id=%s', device_id
            )
    else:
        now = time.monotonic()
        with _local_lock:
            cached = _local_cache.get(device_id)
            if cached and cached[0] > now:
                return list(cached[1])

    user_ids = [
        int(binding.user_id)
        for binding in DeviceBinding.query.filter_by(
            device_id=device_id, is_deleted=False
        ).all()
    ]
    if client is not None:
        try:
            client.setex(_cache_key(device_id), ttl, json.dumps(user_ids, separators=(',', ':')))
        except redis.RedisError:
            current_app.logger.warning(
                'Device binding Redis cache write failed device_id=%s', device_id
            )
    else:
        with _local_lock:
            _local_cache[device_id] = (time.monotonic() + ttl, list(user_ids))
    return user_ids


def invalidate_device_binding_user_ids(device_id: int) -> None:
    device_id = int(device_id)
    with _local_lock:
        _local_cache.pop(device_id, None)
    client = _redis_client()
    if client is not None:
        try:
            client.delete(_cache_key(device_id))
        except redis.RedisError:
            current_app.logger.warning(
                'Device binding Redis cache invalidation failed device_id=%s', device_id
            )


def _register_events() -> None:
    global _events_registered
    if _events_registered:
        return
    _events_registered = True

    @event.listens_for(Session, 'before_flush')
    def remember_changed_bindings(session, _flush_context, _instances):
        changed = session.info.setdefault('changed_device_binding_ids', set())
        for obj in session.new.union(session.dirty).union(session.deleted):
            if isinstance(obj, DeviceBinding) and obj.device_id is not None:
                changed.add(int(obj.device_id))

    @event.listens_for(Session, 'after_commit')
    def invalidate_changed_bindings(session):
        changed = session.info.pop('changed_device_binding_ids', set())
        for device_id in changed:
            invalidate_device_binding_user_ids(device_id)

    @event.listens_for(Session, 'after_rollback')
    def forget_changed_bindings(session):
        session.info.pop('changed_device_binding_ids', None)


_register_events()
