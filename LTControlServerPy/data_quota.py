from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
import json
from typing import Optional

from extensions import db
from models.config import DataQuotaStat, SystemConfig, UserProfileConfig


SCOPE_LOCAL_COLLECTION = 'local_collection'
SCOPE_REMOTE_COLLECTION = 'remote_collection'
SCOPE_INSPECTION = 'inspection'

_CACHE_TTL = timedelta(hours=1)
_quota_cache: dict[tuple[str, str, str], dict] = {}


@dataclass
class QuotaDecision:
    allowed: bool
    scope: str
    config_key: str
    count: int
    limit: int
    ratio: float
    blocked: bool
    warning: Optional[str] = None


def clear_quota_cache() -> None:
    _quota_cache.clear()


def _now_utc():
    return datetime.now(timezone.utc)


def _naive_utc_now():
    return datetime.utcnow()


def _normalize_key(value) -> str:
    text = str(value or '').strip()
    return text[:120] if text else 'unknown'


def _safe_positive_int(value, default=0, max_value=10_000_000):
    try:
        parsed = int(value)
    except (TypeError, ValueError):
        return default
    if parsed < 0:
        return default
    return min(parsed, max_value)


def _get_system_int(category: str, key: str, default=0) -> int:
    row = SystemConfig.query.filter_by(category=category, key=key).first()
    if not row:
        return default
    return _safe_positive_int(row.value, default)


def _get_profile_json(user_id: Optional[int]) -> dict:
    if not user_id:
        return {}
    row = UserProfileConfig.query.filter_by(user_id=user_id, is_deleted=False).first()
    if not row or not row.config_json:
        return {}
    try:
        decoded = json.loads(row.config_json)
    except Exception:
        return {}
    return decoded if isinstance(decoded, dict) else {}


def get_local_serial_sync_limit(user_id: Optional[int]) -> int:
    # 修改时间：2026-07-06  修改原因：电脑端本地串口配置同步数量由账号级设置控制；未设置时允许用系统默认值兜底。
    global_limit = _get_system_int('device_sync', 'local_serial_config_limit', 0)
    profile = _get_profile_json(user_id)
    if 'localSerialSyncConfigLimit' in profile:
        override = _safe_positive_int(profile.get('localSerialSyncConfigLimit'), 0, 10000)
        return override if override > 0 else global_limit
    return global_limit


def get_scope_limit(scope: str, user_id: Optional[int]) -> int:
    # 修改时间：2026-07-06  修改原因：本地采集、远程采集、巡检采集需要分开配置最大数据记录数，且账号配置优先于系统默认值。
    profile_key = {
        SCOPE_LOCAL_COLLECTION: 'dataLimitLocalCollection',
        SCOPE_REMOTE_COLLECTION: 'dataLimitRemoteCollection',
        SCOPE_INSPECTION: 'dataLimitInspection',
    }.get(scope)
    system_key = f'{scope}_max_records'
    global_limit = _get_system_int('data_quota', system_key, 0)
    profile = _get_profile_json(user_id)
    if profile_key and profile_key in profile:
        override = _safe_positive_int(profile.get(profile_key), 0)
        return override if override > 0 else global_limit
    return global_limit


def _stat_cache_key(user_code: str, scope: str, config_key: str):
    return (user_code or '', scope, _normalize_key(config_key))


def _is_cache_fresh(item: dict) -> bool:
    calculated = item.get('last_calculated_at')
    if not isinstance(calculated, datetime):
        return False
    return (_naive_utc_now() - calculated) < _CACHE_TTL


def _row_to_cache(row: DataQuotaStat) -> dict:
    return {
        'record_count': int(row.record_count or 0),
        'limit_count': int(row.limit_count or 0),
        'usage_ratio': float(row.usage_ratio or 0),
        'is_blocked': bool(row.is_blocked),
        'last_calculated_at': row.last_calculated_at,
    }


def _count_local_collection(user_code: str, config_key: str) -> int:
    from models.data import DataCollectionPacket, DataCollectionRecord, RawDataCollectionPacket, RawDataCollectionRecord

    key = _normalize_key(config_key)
    normal_count = (
        db.session.query(db.func.count(DataCollectionPacket.id))
        .join(DataCollectionRecord, DataCollectionPacket.data_collection_record_uid == DataCollectionRecord.uid)
        .filter(
            DataCollectionRecord.user_code == user_code,
            DataCollectionRecord.is_deleted == False,
            DataCollectionPacket.is_deleted == False,
            db.func.coalesce(db.cast(DataCollectionRecord.mt_code, db.String), DataCollectionRecord.show_name, DataCollectionRecord.uid) == key,
        )
        .scalar()
    ) or 0
    raw_count = (
        db.session.query(db.func.count(RawDataCollectionPacket.id))
        .join(RawDataCollectionRecord, RawDataCollectionPacket.raw_data_collection_record_uid == RawDataCollectionRecord.uid)
        .filter(
            RawDataCollectionRecord.user_code == user_code,
            RawDataCollectionRecord.is_deleted == False,
            RawDataCollectionPacket.is_deleted == False,
            db.func.coalesce(RawDataCollectionRecord.show_name, RawDataCollectionRecord.uid) == key,
        )
        .scalar()
    ) or 0
    return int(normal_count) + int(raw_count)


def _count_inspection(user_code: str, config_key: str) -> int:
    from models.data import DataInspectionPacket, DataInspectionPoint

    key = _normalize_key(config_key)
    return int((
        db.session.query(db.func.count(DataInspectionPacket.id))
        .join(DataInspectionPoint, DataInspectionPacket.data_inspection_point_uid == DataInspectionPoint.uid)
        .filter(
            DataInspectionPoint.user_code == user_code,
            DataInspectionPoint.is_deleted == False,
            DataInspectionPacket.is_deleted == False,
            db.func.coalesce(db.cast(DataInspectionPoint.mt_code, db.String), DataInspectionPoint.show_name, DataInspectionPoint.uid) == key,
        )
        .scalar()
    ) or 0)


def _count_remote_collection(config_key: str) -> int:
    from models.device import Device, DeviceStreamMeta

    key = _normalize_key(config_key)
    return int((
        db.session.query(db.func.coalesce(db.func.sum(DeviceStreamMeta.total_packets), 0))
        .join(Device, DeviceStreamMeta.device_id == Device.id)
        .filter(
            Device.business_device_id == key,
            Device.is_deleted == False,
            DeviceStreamMeta.is_deleted == False,
        )
        .scalar()
    ) or 0)


def _count_records(scope: str, user_code: str, config_key: str) -> int:
    if scope == SCOPE_LOCAL_COLLECTION:
        return _count_local_collection(user_code, config_key)
    if scope == SCOPE_INSPECTION:
        return _count_inspection(user_code, config_key)
    if scope == SCOPE_REMOTE_COLLECTION:
        return _count_remote_collection(config_key)
    return 0


def refresh_quota_stat(scope: str, user_code: str, user_id: Optional[int], config_key: str, config_label: str = '') -> DataQuotaStat:
    config_key = _normalize_key(config_key)
    limit = get_scope_limit(scope, user_id)
    count = _count_records(scope, user_code, config_key)
    ratio = (count / limit) if limit > 0 else 0.0
    blocked = limit > 0 and count >= limit

    row = DataQuotaStat.query.filter_by(
        user_code=user_code,
        scope=scope,
        config_key=config_key,
        is_deleted=False,
    ).first()
    if not row:
        row = DataQuotaStat(
            user_code=user_code,
            user_id=user_id,
            scope=scope,
            config_key=config_key,
            create_date_time=_now_utc(),
        )
        db.session.add(row)
    row.user_id = user_id
    row.config_label = (config_label or config_key)[:200]
    row.record_count = count
    row.limit_count = limit
    row.usage_ratio = ratio
    row.is_blocked = blocked
    row.last_calculated_at = _naive_utc_now()
    row.update_date_time = _now_utc()

    _quota_cache[_stat_cache_key(user_code, scope, config_key)] = _row_to_cache(row)
    return row


def get_quota_decision(scope: str, user_code: str, user_id: Optional[int], config_key: str, config_label: str = '') -> QuotaDecision:
    config_key = _normalize_key(config_key)
    limit = get_scope_limit(scope, user_id)
    if limit <= 0:
        return QuotaDecision(True, scope, config_key, 0, 0, 0.0, False)

    key = _stat_cache_key(user_code, scope, config_key)
    cached = _quota_cache.get(key)
    if cached is None or not _is_cache_fresh(cached):
        row = DataQuotaStat.query.filter_by(
            user_code=user_code,
            scope=scope,
            config_key=config_key,
            is_deleted=False,
        ).first()
        if row and row.last_calculated_at and (_naive_utc_now() - row.last_calculated_at) < _CACHE_TTL:
            cached = _row_to_cache(row)
            _quota_cache[key] = cached
        else:
            row = refresh_quota_stat(scope, user_code, user_id, config_key, config_label)
            cached = _row_to_cache(row)

    count = int(cached.get('record_count') or 0)
    stored_limit = int(cached.get('limit_count') or 0)
    effective_limit = limit if limit > 0 else stored_limit
    ratio = (count / effective_limit) if effective_limit > 0 else 0.0
    blocked = effective_limit > 0 and count >= effective_limit
    warning = None
    if not blocked and ratio >= 0.8:
        warning = f'当前数据存储量达到限额的 {round(ratio * 100)}%，请保存历史记录并删除历史报告来释放空间。'
    return QuotaDecision(not blocked, scope, config_key, count, effective_limit, ratio, blocked, warning)


def quota_error_payload(decision: QuotaDecision) -> dict:
    return {
        'Success': False,
        'Message': '当前配置数据记录数已达到上限，请导出历史记录并删除历史报告后再继续采集。',
        'Code': 'DATA_QUOTA_EXCEEDED',
        'Scope': decision.scope,
        'ConfigKey': decision.config_key,
        'CurrentCount': decision.count,
        'LimitCount': decision.limit,
    }
