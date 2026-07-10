# 修改时间：2026-06-12  修改原因：恢复数据看板设备级激活，兼容免费激活模式
from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional

from sqlalchemy.orm import selectinload

from extensions import db
from models.config import SystemConfig
from models.device import Device, DeviceBinding
from models.membership import (
    ActivationCard,
    ActivationCardUsage,
    DeviceMembership,
    MembershipRecord,
)


FREE_ACTIVATION_DAYS = 365
REAPPLY_THRESHOLD_DAYS = 30
ACTIVATION_SETTINGS_CATEGORY = 'activation_settings'
AUTO_BIND_GRANT_NOTE = 'Auto-granted on device bind'


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


def _ensure_utc(dt):
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


# 修改时间：2026-07-09  修改原因：is_activation_code_enabled 在每次 snapshot 缓存失效时都会被调用，
# 原来直接查询 SystemConfig 表，高频下会造成不必要的 DB 压力。
# 改为优先读 Redis 缓存（TTL 60s），只有缓存不存在时才落库，大幅减少 DB 查询次数。
_ACTIVATION_CODE_ENABLED_CACHE_KEY = 'ltcontrol:config:activation_code_enabled'


def _clear_activation_code_enabled_cache() -> None:
    """管理员修改激活码开关后调用此函数使缓存立即失效。"""
    try:
        from dashboard.live_cache import clear_json_cache
        clear_json_cache(_ACTIVATION_CODE_ENABLED_CACHE_KEY)
    except Exception:
        pass


def is_activation_code_enabled() -> bool:
    try:
        from dashboard.live_cache import get_redis_only_cache, set_redis_only_cache
        cached = get_redis_only_cache(_ACTIVATION_CODE_ENABLED_CACHE_KEY)
        if cached is not None:
            return bool(cached.get('v'))
    except Exception:
        pass
    row = SystemConfig.query.filter_by(
        category=ACTIVATION_SETTINGS_CATEGORY,
        key='activation_code_enabled',
    ).first()
    if not row or row.value is None:
        result = False
    else:
        result = str(row.value).lower() in ('true', '1', 'yes')
    try:
        from dashboard.live_cache import set_redis_only_cache
        set_redis_only_cache(_ACTIVATION_CODE_ENABLED_CACHE_KEY, {'v': result}, 60)
    except Exception:
        pass
    return result


def get_device_membership(device_id: int) -> Optional[DeviceMembership]:
    return DeviceMembership.query.filter_by(device_id=device_id, is_deleted=False).first()


def _inactive_status_payload() -> dict:
    return {
        'IsActive': False,
        'EverActivated': False,
        'ExpireAt': None,
        'DaysRemaining': 0,
        'CanRequestFreeActivation': True,
    }


def _is_auto_bind_grant_record(record: MembershipRecord) -> bool:
    return (
        record.activation_type == 'free_grant'
        and (record.note or '').strip() == AUTO_BIND_GRANT_NOTE
        and record.ref_card_id is None
        and record.ref_order_id is None
    )


def has_only_auto_bind_grant_records(device_id: int) -> bool:
    records = MembershipRecord.query.filter_by(
        device_id=device_id,
        is_deleted=False,
    ).all()
    if not records:
        return False
    return all(_is_auto_bind_grant_record(record) for record in records)


def is_stale_auto_bind_membership(membership: Optional[DeviceMembership]) -> bool:
    return bool(
        membership
        and membership.expire_at
        and membership.device_id
        and has_only_auto_bind_grant_records(membership.device_id)
    )


def revoke_stale_auto_bind_grants(device_id: Optional[int] = None) -> int:
    query = DeviceMembership.query.filter_by(is_deleted=False)
    if device_id is not None:
        query = query.filter(DeviceMembership.device_id == device_id)

    now = _utc_now()
    changed = 0
    for membership in query.all():
        if not is_stale_auto_bind_membership(membership):
            continue
        membership.expire_at = None
        membership.update_date_time = now
        for record in MembershipRecord.query.filter_by(
            device_id=membership.device_id,
            is_deleted=False,
        ).all():
            if _is_auto_bind_grant_record(record):
                record.is_deleted = True
                record.update_date_time = now
        changed += 1
    return changed


def user_owns_device(user_id: int, device_id: int) -> bool:
    binding = DeviceBinding.query.filter_by(
        user_id=user_id, device_id=device_id, is_owner=True, is_deleted=False
    ).first()
    return binding is not None


def resolve_device_for_user(user_id: int, business_device_id: str):
    device = Device.query.filter_by(
        business_device_id=business_device_id, is_deleted=False
    ).first()
    if not device:
        return None, '设备不存在'
    if not user_owns_device(user_id, device.id):
        return None, '只有设备主用户才能激活此设备'
    return device, None


def membership_status_payload(membership: Optional[DeviceMembership]) -> dict:
    if not membership or not membership.expire_at or is_stale_auto_bind_membership(membership):
        return _inactive_status_payload()

    expire_at = _ensure_utc(membership.expire_at)
    now = _utc_now()
    is_active = expire_at > now
    days_remaining = max(0, (expire_at - now).days) if is_active else 0
    can_request_free = (
        not is_activation_code_enabled()
        and (not is_active or days_remaining <= REAPPLY_THRESHOLD_DAYS)
    )
    return {
        'IsActive': is_active,
        'EverActivated': True,
        'ExpireAt': expire_at.strftime('%Y-%m-%dT%H:%M:%SZ'),
        'DaysRemaining': days_remaining,
        'CanRequestFreeActivation': can_request_free,
    }


def extend_device_membership(
    device_id: int,
    user_id: int,
    duration_days: int,
    activation_type: str,
    *,
    ref_card_id=None,
    operator_id=None,
    note=None,
):
    now = _utc_now()
    membership = get_device_membership(device_id)
    if not membership:
        membership = DeviceMembership(device_id=device_id)
        db.session.add(membership)
    elif is_stale_auto_bind_membership(membership):
        membership.expire_at = None

    current_expire = _ensure_utc(membership.expire_at)
    start_date = current_expire if current_expire and current_expire > now else now
    new_expire = start_date + timedelta(days=duration_days)
    membership.expire_at = new_expire

    record = MembershipRecord(
        user_id=user_id,
        device_id=device_id,
        activation_type=activation_type,
        duration_days=duration_days,
        start_date=start_date,
        end_date=new_expire,
        ref_card_id=ref_card_id,
        operator_id=operator_id,
        note=note,
    )
    db.session.add(record)
    db.session.flush()
    return membership, record


def activation_card_usage_count(card_id: int) -> int:
    return ActivationCardUsage.query.filter_by(
        card_id=card_id,
        is_deleted=False,
    ).count()


def consume_activation_card_for_device(
    *,
    card_code: str,
    user_id: int,
    device_id: int,
    note: str = None,
):
    """Consume one activation quota from a card and activate one concrete device."""
    normalized_code = (card_code or '').strip().upper()
    if not normalized_code:
        return None, None, None, '请输入激活码'

    card = (
        ActivationCard.query.filter_by(
            code_hash=ActivationCard.hash_code(normalized_code),
            is_deleted=False,
        )
        .with_for_update()
        .first()
    )
    if not card:
        return None, None, None, '激活码无效'
    if getattr(card, 'is_disabled', False):
        return card, None, None, '该激活码已被禁用'

    duration_days = int(card.duration_days_effective or 0)
    if duration_days <= 0:
        return card, None, None, '激活码时长无效'

    used_count = activation_card_usage_count(card.id)
    limit = card.activation_limit_effective
    if used_count >= limit:
        card.is_used = True
        return card, None, None, '该激活码可激活设备数量已用完'

    membership, record = extend_device_membership(
        device_id=device_id,
        user_id=user_id,
        duration_days=duration_days,
        activation_type='card',
        ref_card_id=card.id,
        note=note or f'Card category: {card.card_name_snapshot or (card.category.name if card.category else "")}',
    )

    now = _utc_now()
    usage = ActivationCardUsage(
        card_id=card.id,
        user_id=user_id,
        device_id=device_id,
        membership_record_id=record.id,
        activated_at=now,
        expire_before=record.start_date,
        expire_after=record.end_date,
        note=note,
    )
    db.session.add(usage)

    next_count = used_count + 1
    card.is_used = next_count >= limit
    card.used_by_user_id = user_id
    card.used_by_device_id = device_id
    card.used_at = now
    card.update_date_time = now
    return card, membership, record, None


def can_apply_free_activation(membership: Optional[DeviceMembership]):
    if is_activation_code_enabled():
        return False, '当前启用激活码，不能免费激活'
    if is_stale_auto_bind_membership(membership):
        return True, None
    if not membership or not membership.expire_at:
        return True, None

    expire_at = _ensure_utc(membership.expire_at)
    now = _utc_now()
    if expire_at <= now:
        return True, None

    days_remaining = (expire_at - now).days
    if days_remaining <= REAPPLY_THRESHOLD_DAYS:
        return True, None
    return False, f'设备仍有 {days_remaining} 天有效期，剩余 {REAPPLY_THRESHOLD_DAYS} 天内才允许再次免费激活'


def check_device_active(device_id: int) -> bool:
    membership = get_device_membership(device_id)
    return bool(membership and membership.is_active)


def activation_type_label(activation_type: str) -> str:
    return {
        'card': '卡密激活',
        'payment': '在线支付',
        'free_grant': '免费激活',
        'admin_grant': '管理员授予',
    }.get(activation_type or '', activation_type or '-')


def activation_records_query(device_id: int):
    return (
        MembershipRecord.query.options(
            selectinload(MembershipRecord.user),
            selectinload(MembershipRecord.operator),
            selectinload(MembershipRecord.ref_card).selectinload(ActivationCard.category),
        )
        .filter_by(device_id=device_id, is_deleted=False)
        .filter(db.or_(
            MembershipRecord.activation_type != 'free_grant',
            MembershipRecord.note.is_(None),
            MembershipRecord.note != AUTO_BIND_GRANT_NOTE,
        ))
        .order_by(MembershipRecord.id.desc())
    )


def paginate_activation_records(device_id: int, page: int = 1, per_page: int = 50):
    page = max(1, int(page or 1))
    per_page = min(max(1, int(per_page or 50)), 200)
    return activation_records_query(device_id).paginate(
        page=page,
        per_page=per_page,
        error_out=False,
    )


def serialize_activation_record(record: MembershipRecord) -> dict:
    card_type = None
    if record.ref_card:
        card_type = (
            record.ref_card.card_name_snapshot
            or (record.ref_card.category.name if record.ref_card.category else None)
        )

    # 修改时间：2026-07-10  修改原因：数据库时间按 UTC 保存；旧接口输出不带时区的字符串，
    # Flutter 会误认为它是手机本地时间，导致远程采集激活时间与服务器实际时间产生时区偏差。
    # 统一输出带 Z 的 ISO-8601 UTC 时间，让客户端可可靠转换为本地时区。
    def utc_iso(value):
        if not value:
            return ''
        return _ensure_utc(value).isoformat().replace('+00:00', 'Z')

    return {
        'Id': record.id,
        'ActivationType': record.activation_type,
        'ActivationTypeLabel': activation_type_label(record.activation_type),
        'DurationDays': record.duration_days,
        'StartDate': utc_iso(record.start_date),
        'EndDate': utc_iso(record.end_date),
        'ActionTime': utc_iso(record.create_date_time),
        'CardType': card_type or '-',
        'CardId': record.ref_card.id if record.ref_card else None,
        'User': record.user.login_name if record.user else '',
        'UserRealName': record.user.real_name if record.user else '',
        'Operator': record.operator.login_name if record.operator else '-',
        'Note': record.note or '',
    }
