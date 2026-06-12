# 修改时间：2026-06-12  修改原因：恢复监听看板设备级激活，兼容免费激活模式
from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional

from extensions import db
from models.config import SystemConfig
from models.device import Device, DeviceBinding
from models.membership import DeviceMembership, MembershipRecord


FREE_ACTIVATION_DAYS = 365
REAPPLY_THRESHOLD_DAYS = 30
ACTIVATION_SETTINGS_CATEGORY = 'activation_settings'


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


def _ensure_utc(dt):
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


def is_activation_code_enabled() -> bool:
    row = SystemConfig.query.filter_by(
        category=ACTIVATION_SETTINGS_CATEGORY,
        key='activation_code_enabled',
    ).first()
    if not row or row.value is None:
        return False
    return str(row.value).lower() in ('true', '1', 'yes')


def get_device_membership(device_id: int) -> Optional[DeviceMembership]:
    return DeviceMembership.query.filter_by(device_id=device_id, is_deleted=False).first()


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
    if not membership or not membership.expire_at:
        return {
            'IsActive': False,
            'EverActivated': False,
            'ExpireAt': None,
            'DaysRemaining': 0,
            'CanRequestFreeActivation': True,
        }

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


def can_apply_free_activation(membership: Optional[DeviceMembership]):
    if is_activation_code_enabled():
        return False, '当前启用激活码，不能免费激活'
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


def maybe_grant_free_activation_on_bind(device_id: int, user_id: int):
    """Activation-code disabled means newly-bound devices get one free year."""
    if is_activation_code_enabled() or check_device_active(device_id):
        return get_device_membership(device_id)

    membership = get_device_membership(device_id)
    allowed, _ = can_apply_free_activation(membership)
    if not allowed:
        return membership

    membership, _ = extend_device_membership(
        device_id=device_id,
        user_id=user_id,
        duration_days=FREE_ACTIVATION_DAYS,
        activation_type='free_grant',
        note='Auto-granted on device bind',
    )
    return membership
