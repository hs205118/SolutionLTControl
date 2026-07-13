from __future__ import annotations

from datetime import datetime, timezone

from extensions import db
from models.device import (
    Device,
    DeviceBinding,
    DeviceShareInvitation,
    DeviceStreamMeta,
)
from models.measurement import MeasurementReport, MonitorMeasurementSession
from models.membership import DeviceMembership, MembershipRecord
from storage.sqlite_session_store import get_session_data_store


def _ensure_utc(dt):
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


def reset_monitor_device_activation(device_id: int, *, when=None) -> None:
    now = when or datetime.now(timezone.utc)

    MembershipRecord.query.filter_by(
        device_id=device_id,
        is_deleted=False,
    ).update(
        {'is_deleted': True, 'update_date_time': now},
        synchronize_session=False,
    )

    membership = DeviceMembership.query.filter_by(
        device_id=device_id,
        is_deleted=False,
    ).first()
    if membership:
        membership.expire_at = None
        membership.update_date_time = now


def clear_rebound_activation_if_stale(device_id: int, bound_at) -> bool:
    """Remove activation inherited from a previous binding.

    Legacy unbind code left device_memberships/membership_records behind. If a
    local device is rebound and all activation records predate the current
    binding, that activation belongs to the old binding and must not carry over.
    """
    bound_at = _ensure_utc(bound_at)
    if bound_at is None:
        return False

    membership = DeviceMembership.query.filter_by(
        device_id=device_id,
        is_deleted=False,
    ).first()
    if not membership or not membership.expire_at:
        return False

    records = MembershipRecord.query.filter_by(
        device_id=device_id,
        is_deleted=False,
    ).all()
    if not records:
        reset_monitor_device_activation(device_id)
        return True

    latest_record_time = None
    for record in records:
        record_time = _ensure_utc(record.create_date_time or record.start_date)
        if record_time and (latest_record_time is None or record_time > latest_record_time):
            latest_record_time = record_time

    if latest_record_time is not None and latest_record_time < bound_at:
        reset_monitor_device_activation(device_id)
        return True
    return False


def reset_monitor_device_after_owner_unbind(device_id: int, *, when=None) -> None:
    """Clear all device-scoped monitor board state when an owner unbinds.

    Reusing a local hardware id should behave like a fresh device binding. Keep
    the Device row and stream meta row for stable ids, but remove user-facing
    ownership, history, invitations, reports, and activation state.
    """
    now = when or datetime.now(timezone.utc)

    DeviceBinding.query.filter_by(device_id=device_id, is_deleted=False).update(
        {'is_deleted': True, 'update_date_time': now},
        synchronize_session=False,
    )
    DeviceShareInvitation.query.filter_by(
        device_id=device_id,
        is_deleted=False,
    ).update(
        {'is_deleted': True, 'update_date_time': now},
        synchronize_session=False,
    )
    session_ids = [
        row[0]
        for row in MonitorMeasurementSession.query.with_entities(
            MonitorMeasurementSession.id
        ).filter_by(device_id=device_id, is_deleted=False).all()
    ]
    for session_id in session_ids:
        get_session_data_store().discard(session_id)
    MeasurementReport.query.filter(
        MeasurementReport.session_id.in_(session_ids)
    ).update(
        {'is_deleted': True, 'update_date_time': now},
        synchronize_session=False,
    )
    MonitorMeasurementSession.query.filter_by(
        device_id=device_id,
        is_deleted=False,
    ).update(
        {'is_deleted': True, 'update_date_time': now},
        synchronize_session=False,
    )
    reset_monitor_device_activation(device_id, when=now)

    DeviceStreamMeta.query.filter_by(
        device_id=device_id,
        is_deleted=False,
    ).update(
        {
            'total_packets': 0,
            'last_data_time': None,
            'first_data_time': None,
            'update_date_time': now,
        },
        synchronize_session=False,
    )

    device = db.session.get(Device, device_id)
    if device:
        device.is_active = False
        device.update_date_time = now


def unbind_monitor_device_binding(binding: DeviceBinding, *, actor_is_admin=False) -> None:
    """Unbind a monitor-board binding using owner/share-aware semantics."""
    now = datetime.now(timezone.utc)
    if binding.is_owner or actor_is_admin:
        reset_monitor_device_after_owner_unbind(binding.device_id, when=now)
        return

    binding.is_deleted = True
    binding.update_date_time = now
    DeviceShareInvitation.query.filter(
        DeviceShareInvitation.device_id == binding.device_id,
        DeviceShareInvitation.is_deleted == False,
        db.or_(
            DeviceShareInvitation.from_user_id == binding.user_id,
            DeviceShareInvitation.to_user_id == binding.user_id,
        ),
    ).update(
        {'is_deleted': True, 'update_date_time': now},
        synchronize_session=False,
    )
