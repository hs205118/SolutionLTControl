from datetime import datetime, timedelta, timezone
from flask import Blueprint, request, jsonify, g
from extensions import db
from models.device import Device, DeviceBinding, ActivationCode
from models.membership import UserMembership, MembershipRecord
from utils import jwt_required

# 修改时间：2026-06-01  修改原因：明确 entitlement 为旧版兼容接口，新代码请使用 /api/membership/activateCard
entitlement_bp = Blueprint('entitlement', __name__)


@entitlement_bp.route('/activateCode', methods=['POST'])
@jwt_required
def activate_code():
    data = request.get_json(silent=True) or {}
    code = (data.get('Code') or '').strip()
    if not code:
        return jsonify(Success=False, Message='Code required')

    act = ActivationCode.query.filter_by(code=code, is_deleted=False).first()
    if not act:
        return jsonify(Success=False, Message='Invalid activation code')
    if act.is_used:
        return jsonify(Success=False, Message='Activation code already used')

    act.is_used = True
    act.used_by_user_id = g.jwt_user_id
    act.used_at = datetime.now(timezone.utc)

    # 修改时间：2026-05-31  修改原因：旧激活码接口补齐会员状态联动，确保激活后可连接与同步
    now = datetime.now(timezone.utc)
    membership = UserMembership.query.filter_by(user_id=g.jwt_user_id, is_deleted=False).first()
    if not membership:
        membership = UserMembership(user_id=g.jwt_user_id)
        db.session.add(membership)

    current_expire = membership.expire_at
    if current_expire and current_expire.tzinfo is None:
        current_expire = current_expire.replace(tzinfo=timezone.utc)
    start_date = current_expire if current_expire and current_expire > now else now
    expire_time = start_date + timedelta(days=act.duration_days)
    membership.expire_at = expire_time

    db.session.add(MembershipRecord(
        user_id=g.jwt_user_id,
        activation_type='card',
        duration_days=act.duration_days,
        start_date=start_date,
        end_date=expire_time,
        note=f'Legacy activation code: {act.plan}',
    ))
    db.session.commit()

    return jsonify(
        Success=True,
        Message='activated',
        Data={
            'Plan': act.plan,
            'DurationDays': act.duration_days,
            'ExpireAt': expire_time.isoformat(),
        },
    )


@entitlement_bp.route('/grantDeviceAccess', methods=['POST'])
@jwt_required
def grant_device_access():
    data = request.get_json(silent=True) or {}
    business_device_id = (data.get('BusinessDeviceId') or '').strip()
    target_user_id = data.get('TargetUserId')
    if not business_device_id or not target_user_id:
        return jsonify(Success=False, Message='BusinessDeviceId and TargetUserId required')

    device = Device.query.filter_by(business_device_id=business_device_id, is_deleted=False).first()
    if not device:
        return jsonify(Success=False, Message='Device not found')

    owner_binding = DeviceBinding.query.filter_by(
        user_id=g.jwt_user_id, device_id=device.id, is_deleted=False, is_owner=True
    ).first()
    if not owner_binding:
        return jsonify(Success=False, Message='Only owner can grant access')

    binding = DeviceBinding.query.filter_by(
        user_id=int(target_user_id), device_id=device.id, is_deleted=False
    ).first()
    if not binding:
        binding = DeviceBinding(
            user_id=int(target_user_id),
            device_id=device.id,
            binding_source='grant',
            is_owner=False,
        )
        db.session.add(binding)

    binding.can_view = bool(data.get('CanView', True))
    binding.can_measure = bool(data.get('CanMeasure', True))
    binding.can_delete = bool(data.get('CanDelete', False))
    binding.can_download = bool(data.get('CanDownload', True))
    db.session.commit()
    return jsonify(Success=True, Message='granted')

