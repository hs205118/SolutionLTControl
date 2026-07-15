# 修改时间：2026-06-02  修改原因：新增上传频率限制模块，保护服务器免受高频写入冲击
"""
上传频率限制（Upload Rate Limiting）

- 全局默认限制：所有用户共享一个最小上传间隔（ms），默认0=不限制。
- 用户级覆盖：可为特定用户设置独立间隔，优先级高于全局设置。
- 直连上传：按 user_id 跟踪冷却时间。
- 中转上传：按 hardware_id 跟踪冷却时间，间隔值取设备归属用户的配置。
- 配置存储：使用 SystemConfig 表（category='upload_rate_limit'）。
- 配置缓存：60秒TTL避免频繁读库；后台修改后调用 clear_config_cache() 立即生效。
"""
from __future__ import annotations

import threading
import time
from typing import Optional

import redis
from flask import current_app, has_app_context
from redis_support import get_redis_client

_lock = threading.Lock()

# 按 user_id 跟踪直连上传的最后时间
_user_last: dict[int, float] = {}
# 按 hardware_id 跟踪中转上传的最后时间
_device_last: dict[str, float] = {}

# 配置缓存：key=(user_id or None) → (limit_ms, expire_at)
_config_cache: dict[Optional[int], tuple[int, float]] = {}
_CACHE_TTL = 60.0  # 秒
_LAST_SEEN_TTL = 3600.0
_last_cleanup = 0.0
_seen_config_version: str | None = None

_RATE_SCRIPT = """
local ttl = redis.call('PTTL', KEYS[1])
if ttl > 0 then return {0, ttl} end
redis.call('PSETEX', KEYS[1], ARGV[1], '1')
return {1, 0}
"""


def _redis_client():
    if not has_app_context():
        return None
    url = (current_app.config.get('REDIS_URL') or '').strip()
    if not url:
        return None
    return get_redis_client(
        url,
        profile='coordination',
        socket_timeout=2,
        max_connections=int(current_app.config.get('REDIS_MAX_CONNECTIONS', 500)),
    )


def _required() -> bool:
    return bool(
        has_app_context() and
        current_app.config.get('DISTRIBUTED_COORDINATION_REQUIRED')
    )


def _cleanup_last_seen(now: float) -> None:
    """定期删除已远超冷却窗口的键，避免字典随历史设备数持续增长。"""
    global _last_cleanup
    if now - _last_cleanup < _CACHE_TTL:
        return
    cutoff = now - _LAST_SEEN_TTL
    for values in (_user_last, _device_last):
        for key, seen_at in list(values.items()):
            if seen_at < cutoff:
                values.pop(key, None)
    _last_cleanup = now


# ─── 配置读取 ──────────────────────────────────────────────────────────────────

def _fetch_limit_ms_from_db(user_id: Optional[int]) -> int:
    """从 SystemConfig 读取该用户的最小间隔(ms)，先查用户级再查全局，均不存在则返回0。"""
    from models.config import SystemConfig
    if user_id is not None:
        per_user = SystemConfig.query.filter_by(
            category='upload_rate_limit', key=f'user_{user_id}_ms'
        ).first()
        if per_user and per_user.value:
            try:
                v = int(per_user.value)
                return max(0, v)
            except (ValueError, TypeError):
                pass
    global_cfg = SystemConfig.query.filter_by(
        category='upload_rate_limit', key='global_ms'
    ).first()
    if global_cfg and global_cfg.value:
        try:
            v = int(global_cfg.value)
            return max(0, v)
        except (ValueError, TypeError):
            pass
    return 0


def get_limit_ms(user_id: Optional[int]) -> int:
    """获取用户的最小上传间隔(ms)，带60秒缓存。"""
    global _seen_config_version
    cache_key = user_id
    now = time.monotonic()
    client = _redis_client()
    if client is not None:
        try:
            version = client.get('lt:upload-rate:config-version') or '0'
            with _lock:
                if _seen_config_version != version:
                    _config_cache.clear()
                    _seen_config_version = version
        except redis.RedisError:
            if _required():
                raise
    with _lock:
        _cleanup_last_seen(now)
        if cache_key in _config_cache:
            val, exp = _config_cache[cache_key]
            if now < exp:
                return val
    # 缓存失效，重新从数据库读取（不在锁内读DB，避免死锁）
    val = _fetch_limit_ms_from_db(user_id)
    with _lock:
        _config_cache[cache_key] = (val, now + _CACHE_TTL)
    return val


def clear_config_cache() -> None:
    """管理员修改配置后调用此函数立即使缓存失效。"""
    with _lock:
        _config_cache.clear()
    client = _redis_client()
    if client is not None:
        try:
            client.incr('lt:upload-rate:config-version')
        except redis.RedisError:
            if _required():
                raise


def _check_redis_limit(key: str, limit_ms: int) -> tuple[bool, int] | None:
    client = _redis_client()
    if client is None:
        if _required():
            raise RuntimeError('Redis is required for distributed upload rate limiting')
        return None
    try:
        allowed, retry_ms = client.eval(_RATE_SCRIPT, 1, key, int(limit_ms))
        return bool(int(allowed)), max(0, int(retry_ms))
    except redis.RedisError:
        if _required():
            raise
        return None


# ─── 频率检测 ──────────────────────────────────────────────────────────────────

def check_user_limit(user_id: int) -> tuple[bool, int]:
    """
    检查直连上传的频率限制（按 user_id）。
    返回 (allowed, retry_after_ms)。
    allowed=True 时已更新最后时间戳；False 时不更新。
    """
    limit_ms = get_limit_ms(user_id)
    if limit_ms <= 0:
        return True, 0
    distributed = _check_redis_limit(f'lt:upload-rate:user:{int(user_id)}', limit_ms)
    if distributed is not None:
        return distributed
    now = time.monotonic()
    with _lock:
        _cleanup_last_seen(now)
        last = _user_last.get(user_id, 0.0)
        elapsed_ms = (now - last) * 1000.0
        if elapsed_ms < limit_ms:
            return False, int(limit_ms - elapsed_ms)
        _user_last[user_id] = now
    return True, 0


def check_device_limit(hardware_id: str, owner_user_id: Optional[int]) -> tuple[bool, int]:
    """
    检查中转上传的频率限制（按 hardware_id，间隔值取归属用户配置）。
    返回 (allowed, retry_after_ms)。
    """
    limit_ms = get_limit_ms(owner_user_id)
    if limit_ms <= 0:
        return True, 0
    distributed = _check_redis_limit(f'lt:upload-rate:device:{hardware_id}', limit_ms)
    if distributed is not None:
        return distributed
    now = time.monotonic()
    with _lock:
        _cleanup_last_seen(now)
        last = _device_last.get(hardware_id, 0.0)
        elapsed_ms = (now - last) * 1000.0
        if elapsed_ms < limit_ms:
            return False, int(limit_ms - elapsed_ms)
        _device_last[hardware_id] = now
    return True, 0
