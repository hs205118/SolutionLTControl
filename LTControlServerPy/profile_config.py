import json
import re
from datetime import datetime, timezone

from extensions import db
from models.config import SystemConfig, UserProfileConfig


BOOL_FIELDS = {
    'useLiteMode',
    'enableInspection',
    'enableCollectionInspectionGroup',
    'enableMonitorBoardGroup',
    'enableDataCollection',
    'enableServerMonitorDevices',
    'enableLocalMonitorDevices',
    'syncData',
    'enableMockDevice',
    'enableBleFilter',
}
LANGUAGE_RE = re.compile(r'^[A-Za-z0-9_-]{2,20}$')
# 修改时间：2026-07-12  修改原因：电脑端布局和实时值字号已纳入个人中心配置，需允许在同账号的电脑设备间安全同步。
INT_LIMIT_FIELDS = {
    'desktopRealtimeFontSize': 96,
}
ADMIN_MANAGED_INT_LIMIT_FIELDS = {
    'localSerialSyncConfigLimit': 10000,
    'dataLimitLocalCollection': 10000000,
    'dataLimitRemoteCollection': 10000000,
    'dataLimitInspection': 10000000,
}
ADMIN_MANAGED_GLOBAL_DEFAULTS = {
    'localSerialSyncConfigLimit': ('device_sync', 'local_serial_config_limit'),
    'dataLimitLocalCollection': ('data_quota', 'local_collection_max_records'),
    'dataLimitRemoteCollection': ('data_quota', 'remote_collection_max_records'),
    'dataLimitInspection': ('data_quota', 'inspection_max_records'),
}


def _sanitize_int_fields(value, fields):
    result = {}
    for field, max_value in fields.items():
        raw_limit = value.get(field)
        if isinstance(raw_limit, int) and 0 <= raw_limit <= max_value:
            result[field] = raw_limit
    return result


def sanitize_profile_config(value, include_admin_managed=True):
    """Return only profile config fields that are safe to persist and send to clients."""
    # 修改时间：2026-07-06  修改原因：客户端进入个人中心和登录校验 token 时会自动下拉配置，服务端必须先过滤异常字段，避免坏数据导致客户端状态异常。
    if not isinstance(value, dict):
        return None

    result = {}
    for field in BOOL_FIELDS:
        if isinstance(value.get(field), bool):
            result[field] = value[field]

    device_quantity = value.get('deviceQuantity')
    if isinstance(device_quantity, int) and (device_quantity == -1 or 1 <= device_quantity <= 10):
        result['deviceQuantity'] = device_quantity

    desktop_rows = value.get('desktopGridRows')
    desktop_columns = value.get('desktopGridColumns')
    automatic_grid = (
        type(desktop_rows) is int
        and type(desktop_columns) is int
        and desktop_rows == 0
        and desktop_columns == 0
    )
    custom_grid = (
        type(desktop_rows) is int
        and type(desktop_columns) is int
        and 1 <= desktop_rows <= 4
        and 1 <= desktop_columns <= 4
    )
    if automatic_grid or custom_grid:
        result['desktopGridRows'] = desktop_rows
        result['desktopGridColumns'] = desktop_columns

    # 修改时间：2026-07-06  修改原因：新增账号级上传容量限制配置，允许客户端读取后同步到同账号其他设备。
    result.update(_sanitize_int_fields(value, INT_LIMIT_FIELDS))
    if result.get('desktopRealtimeFontSize', 0) < 32:
        result.pop('desktopRealtimeFontSize', None)
    if include_admin_managed:
        # 修改时间：2026-07-06  修改原因：本地串口同步数量上限改为管理员后台配置，普通用户接口只能读取不能写入。
        result.update(_sanitize_int_fields(value, ADMIN_MANAGED_INT_LIMIT_FIELDS))

    theme_index = value.get('themeIndex')
    if isinstance(theme_index, int) and 0 <= theme_index <= 20:
        result['themeIndex'] = theme_index

    for field in ('languageCode', 'configLanguageCode'):
        text = value.get(field)
        if isinstance(text, str):
            text = text.strip()
            if LANGUAGE_RE.match(text):
                result[field] = text

    return result


def _get_system_limit(category, key, max_value):
    row = SystemConfig.query.filter_by(category=category, key=key).first()
    if not row:
        return 0
    try:
        parsed = int(row.value)
    except (TypeError, ValueError):
        return 0
    return max(0, min(parsed, max_value))


def _apply_global_admin_managed_defaults(config):
    # 修改时间：2026-07-06  修改原因：全局容量限制需要随账号配置下发；用户覆盖值为 0 或未设置时表示继承全局默认。
    for field, max_value in ADMIN_MANAGED_INT_LIMIT_FIELDS.items():
        override = config.get(field)
        if isinstance(override, int) and override > 0:
            continue
        category, key = ADMIN_MANAGED_GLOBAL_DEFAULTS[field]
        config[field] = _get_system_limit(category, key, max_value)
    return config


def get_user_profile_config(user_id, include_global_defaults=True):
    row = UserProfileConfig.query.filter_by(user_id=user_id, is_deleted=False).first()
    if not row or not row.config_json:
        sanitized = {}
        return _apply_global_admin_managed_defaults(sanitized) if include_global_defaults else sanitized
    try:
        decoded = json.loads(row.config_json)
    except Exception:
        return {}
    sanitized = sanitize_profile_config(decoded)
    sanitized = sanitized or {}
    if include_global_defaults:
        sanitized = _apply_global_admin_managed_defaults(sanitized)
    return sanitized


def upsert_user_profile_config(user_id, payload):
    sanitized = sanitize_profile_config(payload, include_admin_managed=False)
    if sanitized is None:
        return None

    row = UserProfileConfig.query.filter_by(user_id=user_id, is_deleted=False).first()
    current = {}
    if row and row.config_json:
        try:
            current = sanitize_profile_config(json.loads(row.config_json), include_admin_managed=True) or {}
        except Exception:
            current = {}
    current.update(sanitized)

    now = datetime.now(timezone.utc)
    if not row:
        row = UserProfileConfig(user_id=user_id, create_date_time=now)
        db.session.add(row)
    row.config_json = json.dumps(current, ensure_ascii=False, separators=(',', ':'))
    row.update_date_time = now
    return current


def upsert_admin_managed_profile_config(user_id, payload):
    sanitized = _sanitize_int_fields(payload if isinstance(payload, dict) else {}, ADMIN_MANAGED_INT_LIMIT_FIELDS)
    if not sanitized:
        return None

    row = UserProfileConfig.query.filter_by(user_id=user_id, is_deleted=False).first()
    current = {}
    if row and row.config_json:
        try:
            current = sanitize_profile_config(json.loads(row.config_json), include_admin_managed=True) or {}
        except Exception:
            current = {}
    current.update(sanitized)

    now = datetime.now(timezone.utc)
    if not row:
        row = UserProfileConfig(user_id=user_id, create_date_time=now)
        db.session.add(row)
    row.config_json = json.dumps(current, ensure_ascii=False, separators=(',', ':'))
    row.update_date_time = now
    return current
