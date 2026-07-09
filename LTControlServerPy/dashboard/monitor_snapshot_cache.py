from __future__ import annotations

from datetime import datetime, timezone
from typing import Iterable

from flask import current_app

from dashboard.live_cache import clear_json_cache, get_json_cache, set_json_cache


# 修改时间：2026-07-09  修改原因：snapshot 快照 TTL 从 3s 提升到 5s，降低 cache miss 频率，
# 减少 _build_payload 触发的批量 DB 查询次数，缓解手机端高频轮询时的服务端压力。
def _ttl() -> int:
    return int(current_app.config.get('MONITOR_SNAPSHOT_CACHE_TTL_SECONDS', 5))


def _key(user_id: int, is_admin: bool) -> str:
    scope = 'admin' if is_admin else f'user:{int(user_id)}'
    return f'ltcontrol:monitor:snapshot:{scope}'


def get_monitor_snapshot_cache(user_id: int, is_admin: bool, revision: int):
    cached = get_json_cache(_key(user_id, is_admin))
    if not cached or int(cached.get('Revision') or -1) != int(revision):
        return None
    payload = cached.get('Data')
    if not isinstance(payload, dict):
        return None
    payload['ServerTime'] = datetime.now(timezone.utc).replace(tzinfo=None).isoformat()
    return payload


def set_monitor_snapshot_cache(
    user_id: int,
    is_admin: bool,
    revision: int,
    payload: dict,
) -> None:
    set_json_cache(
        _key(user_id, is_admin),
        {'Revision': int(revision), 'Data': payload},
        _ttl(),
    )


def clear_monitor_snapshot_cache(user_ids: Iterable[int] | None = None) -> None:
    clear_json_cache(_key(0, True))
    for user_id in {int(uid) for uid in (user_ids or []) if uid is not None}:
        clear_json_cache(_key(user_id, False))
