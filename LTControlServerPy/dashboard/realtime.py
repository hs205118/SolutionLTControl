# 修改时间：2026-06-01  修改原因：新增看板实时通知中心，供 SSE 长连接按事件触发推送，减少空轮询
from __future__ import annotations

import logging
import threading
from typing import Iterable


_cond = threading.Condition()
_admin_revision = 0
_user_revisions: dict[int, int] = {}


def notify_dashboard_users(user_ids: Iterable[int] | None = None) -> None:
    """Notify SSE subscribers that dashboard data changed."""
    global _admin_revision
    unique_ids = {int(x) for x in (user_ids or []) if x is not None}
    try:
        from dashboard.monitor_snapshot_cache import clear_monitor_snapshot_cache

        clear_monitor_snapshot_cache(unique_ids)
    except Exception as exc:
        logging.getLogger(__name__).debug('clear monitor snapshot cache skipped: %s', exc)
    with _cond:
        _admin_revision += 1
        for uid in unique_ids:
            _user_revisions[uid] = _user_revisions.get(uid, 0) + 1
        _cond.notify_all()


def get_admin_revision() -> int:
    with _cond:
        return _admin_revision


def get_user_revision(user_id: int) -> int:
    with _cond:
        return _user_revisions.get(int(user_id), 0)


def wait_for_admin_update(last_revision: int, timeout_sec: float = 25.0) -> int:
    with _cond:
        if _admin_revision <= last_revision:
            _cond.wait(timeout=timeout_sec)
        return _admin_revision


def wait_for_user_update(user_id: int, last_revision: int, timeout_sec: float = 25.0) -> int:
    uid = int(user_id)
    with _cond:
        current = _user_revisions.get(uid, 0)
        if current <= last_revision:
            _cond.wait(timeout=timeout_sec)
        return _user_revisions.get(uid, 0)
