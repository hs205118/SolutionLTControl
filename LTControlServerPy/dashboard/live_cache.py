from __future__ import annotations

import json
import threading
from datetime import datetime, timezone

from flask import current_app

try:
    import redis
except Exception:  # pragma: no cover - redis is optional for local tests
    redis = None


_memory_lock = threading.Lock()
_memory_store = {}
_redis_client = None
_redis_client_url = None


def _now_iso():
    return datetime.now(timezone.utc).replace(tzinfo=None).isoformat()


def _key(device_id: int) -> str:
    # 修改时间：2026-07-14  修改原因：说明数据看板实时缓存的设备级索引。
    # 此 key 保存可直接渲染的最近测量值；它与 storage.redis_hot_cache 的
    # session/stream 连续同步缓存用途不同，但二者都不是正式原始数据源。
    return f"ltcontrol:monitor:live:{int(device_id)}"


def _draft_key(scope: str, user_id: int, record_uid: str) -> str:
    safe_scope = ''.join(ch for ch in str(scope) if ch.isalnum() or ch in ('_', '-')) or 'default'
    safe_uid = str(record_uid or 'unknown')[:128]
    return f"ltcontrol:draft:{safe_scope}:{int(user_id)}:{safe_uid}"


def _ttl() -> int:
    return int(current_app.config.get('MONITOR_LIVE_CACHE_TTL_SECONDS', 86400))


def _max_packets() -> int:
    return int(current_app.config.get('MONITOR_LIVE_CACHE_MAX_PACKETS', 5000))


def _client():
    global _redis_client, _redis_client_url
    url = (current_app.config.get('REDIS_URL') or '').strip()
    if not url or redis is None:
        return None
    if _redis_client is None or _redis_client_url != url:
        _redis_client = redis.Redis.from_url(url, decode_responses=True)
        _redis_client_url = url
    return _redis_client


def get_json_cache(key: str):
    client = _client()
    if client is not None:
        raw = client.get(key)
        return json.loads(raw) if raw else None
    with _memory_lock:
        item = _memory_store.get(key)
        if not item:
            return None
        expire_at, payload = item
        if expire_at and datetime.now(timezone.utc).timestamp() > expire_at:
            _memory_store.pop(key, None)
            return None
        return json.loads(json.dumps(payload))


def set_json_cache(key: str, payload: dict, ttl_seconds: int) -> None:
    ttl = max(1, int(ttl_seconds or 1))
    client = _client()
    if client is not None:
        client.setex(key, ttl, json.dumps(payload, ensure_ascii=False))
        return
    with _memory_lock:
        expire_at = datetime.now(timezone.utc).timestamp() + ttl
        _memory_store[key] = (expire_at, json.loads(json.dumps(payload)))


def clear_json_cache(key: str) -> None:
    client = _client()
    if client is not None:
        client.delete(key)
        return
    with _memory_lock:
        _memory_store.pop(key, None)


# 修改时间：2026-07-09  修改原因：为 activation_code_enabled / languages / configs /
# session_detail / history_items 等"仅应在生产 Redis 环境下缓存"的场景提供专用函数。
# 与 get_json_cache/set_json_cache 的区别：这两个函数 **不回退到进程内存**，
# 当 Redis 不可用时（开发/测试环境）直接返回 None / 不写入，保证测试隔离性，
# 避免进程内缓存导致跨 test-case 的数据污染。
def get_redis_only_cache(key: str):
    """仅从 Redis 读取缓存，无 Redis 时返回 None（不使用内存回退）。"""
    client = _client()
    if client is None:
        return None
    raw = client.get(key)
    return json.loads(raw) if raw else None


def set_redis_only_cache(key: str, payload: dict, ttl_seconds: int) -> bool:
    """仅写入 Redis，无 Redis 时为 no-op，返回是否写入成功。"""
    client = _client()
    if client is None:
        return False
    ttl = max(1, int(ttl_seconds or 1))
    client.setex(key, ttl, json.dumps(payload, ensure_ascii=False))
    return True


def _load(device_id: int):
    return get_json_cache(_key(device_id))


def _save(device_id: int, payload: dict):
    set_json_cache(_key(device_id), payload, _ttl())


def clear_live_session(device_id: int, report_id: str | None = None) -> None:
    existing = _load(device_id)
    if report_id and existing and existing.get('ReportId') != report_id:
        return
    client = _client()
    key = _key(device_id)
    if client is not None:
        client.delete(key)
        return
    clear_json_cache(key)


def cache_draft_record(scope: str, user_id: int, record_uid: str, payload: dict) -> None:
    key = _draft_key(scope, user_id, record_uid)
    payload = {
        'Scope': scope,
        'UserId': int(user_id),
        'RecordUid': record_uid,
        'UpdatedAt': _now_iso(),
        'Payload': payload,
    }
    client = _client()
    if client is not None:
        client.setex(key, _ttl(), json.dumps(payload, ensure_ascii=False))
        return
    set_json_cache(key, payload, _ttl())


def clear_draft_record(scope: str, user_id: int, record_uid: str) -> None:
    key = _draft_key(scope, user_id, record_uid)
    client = _client()
    if client is not None:
        client.delete(key)
        return
    clear_json_cache(key)


def get_live_session(device_id: int):
    return _load(device_id)


def upsert_live_session(
    *,
    device,
    user_id: int,
    report_id: str,
    report_name: str,
    status: str,
    packets: list[dict],
    source_type: str = 'local',
):
    """在可靠存储成功后更新数据看板所需的实时快照。

    修改时间：2026-07-14  修改原因：解释 Redis 位于 SQLite 之后的原因。
    packets 已经由调用方写入会话 SQLite；这里按设备汇总最近窗口、统计值和状态，供
    手机端/电脑端/网页看板快速读取。Redis 不可用时仅在开发测试环境回退进程内存，
    缓存内容可随时根据 SQLite 与 MySQL 会话元数据重新构建。
    """
    now_iso = _now_iso()
    existing = _load(device.id) or {}
    if existing.get('ReportId') and existing.get('ReportId') != report_id:
        existing = {}
    all_packets = list(existing.get('Packets') or [])
    all_packets.extend(packets)
    # 连续写入会刷新 Redis key 的 TTL，因此还需按包时间主动裁掉 60 秒以前的数据。
    cutoff = datetime.now(timezone.utc).timestamp() - _ttl()
    recent_packets = []
    for packet in all_packets:
        try:
            packet_time = datetime.fromisoformat(
                str(packet.get('TimeIso') or '').replace('Z', '+00:00')
            )
            if packet_time.tzinfo is None:
                packet_time = packet_time.replace(tzinfo=timezone.utc)
            if packet_time.timestamp() < cutoff:
                continue
        except (TypeError, ValueError):
            pass
        recent_packets.append(packet)
    all_packets = recent_packets
    max_packets = _max_packets()
    if len(all_packets) > max_packets:
        all_packets = all_packets[-max_packets:]

    started_at = existing.get('StartedAt') or (
        packets[0].get('TimeIso') if packets else now_iso
    )
    payload = {
        'DeviceId': device.id,
        'BusinessDeviceId': device.business_device_id,
        'HardwareId': device.hardware_id or '',
        'UserId': int(user_id),
        'ReportId': report_id,
        'ReportName': report_name or existing.get('ReportName') or '',
        'SourceType': source_type or existing.get('SourceType') or 'local',
        'Status': status,
        'StartedAt': started_at,
        'PausedAt': now_iso if status == 'paused' else None,
        'EndedAt': now_iso if status in ('ended', 'saved', 'discarded') else None,
        'UpdatedAt': now_iso,
        'Packets': all_packets,
    }
    _save(device.id, payload)
    return payload


def live_stats(payload: dict):
    packets = payload.get('Packets') or []
    values = [float(p.get('Value') or 0) for p in packets]
    count = len(values)
    decimal_places = max([int(p.get('DecimalPlaces') or 0) for p in packets] or [0])
    if not values:
        return {
            'PacketCount': 0,
            'MinValue': None,
            'MaxValue': None,
            'AvgValue': None,
            'DecimalPlaces': decimal_places,
        }
    return {
        'PacketCount': count,
        'MinValue': _format_value(min(values), decimal_places),
        'MaxValue': _format_value(max(values), decimal_places),
        'AvgValue': _format_value(sum(values) / count, decimal_places),
        'DecimalPlaces': decimal_places,
    }


def _format_value(value, decimal_places: int):
    if value is None:
        return None
    places = max(0, int(decimal_places or 0))
    if places == 0:
        return str(int(round(float(value))))
    return f"{float(value):.{places}f}"


def serialize_live_session(payload: dict):
    stats = live_stats(payload)
    chart_points = list(payload.get('Packets') or [])
    return {
        'SessionId': None,
        'SessionUid': payload.get('ReportId'),
        'IsLive': True,
        'DeviceId': payload.get('DeviceId'),
        'UserId': payload.get('UserId'),
        'SourceType': payload.get('SourceType') or 'local',
        'ReportName': payload.get('ReportName') or '',
        'Status': payload.get('Status') or 'running',
        'StartedAt': payload.get('StartedAt'),
        'PausedAt': payload.get('PausedAt'),
        'EndedAt': payload.get('EndedAt'),
        'SavedAt': None,
        **stats,
        'ChartPoints': chart_points,
        'Data': list(reversed(chart_points)),
    }


def latest_live_packet(payload: dict):
    packets = payload.get('Packets') or []
    return packets[-1] if packets else None
