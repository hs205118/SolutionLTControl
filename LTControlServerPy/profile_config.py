import json
import re
from datetime import datetime, timezone

from extensions import db
from models.config import UserProfileConfig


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


def sanitize_profile_config(value):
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


def get_user_profile_config(user_id):
    row = UserProfileConfig.query.filter_by(user_id=user_id, is_deleted=False).first()
    if not row or not row.config_json:
        return {}
    try:
        decoded = json.loads(row.config_json)
    except Exception:
        return {}
    sanitized = sanitize_profile_config(decoded)
    return sanitized or {}


def upsert_user_profile_config(user_id, payload):
    sanitized = sanitize_profile_config(payload)
    if sanitized is None:
        return None

    row = UserProfileConfig.query.filter_by(user_id=user_id, is_deleted=False).first()
    current = {}
    if row and row.config_json:
        try:
            current = sanitize_profile_config(json.loads(row.config_json)) or {}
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
