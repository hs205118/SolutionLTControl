import uuid
from datetime import datetime, timezone
from flask import Blueprint, request, jsonify, g
from extensions import db
from models.device import Device, DeviceBinding, DeviceStreamMeta
from models.user import User
from utils import jwt_required

device_registry_bp = Blueprint('device_registry', __name__)


def _get_current_user():
    return User.query.filter_by(id=g.jwt_user_id, is_deleted=False).first()


@device_registry_bp.route('/myDevices', methods=['GET'])
@jwt_required
def my_devices():
    bindings = (
        DeviceBinding.query.filter_by(user_id=g.jwt_user_id, is_deleted=False)
        .order_by(DeviceBinding.create_date_time.desc())
        .all()
    )
    rows = []
    for binding in bindings:
        if not binding.device or binding.device.is_deleted:
            continue
        stream_meta = DeviceStreamMeta.query.filter_by(
            device_id=binding.device.id, is_deleted=False
        ).first()
        rows.append(
            {
                'DeviceUid': binding.device.uid,
                'BusinessDeviceId': binding.device.business_device_id,
                'Name': binding.device.name,
                'SourceType': binding.device.source_type,
                'HardwareId': binding.device.hardware_id,
                'IsOwner': binding.is_owner,
                'CanView': binding.can_view,
                'CanMeasure': binding.can_measure,
                'CanDelete': binding.can_delete,
                'CanDownload': binding.can_download,
                'BindingSource': binding.binding_source,
                'LastDataTime': stream_meta.last_data_time.isoformat() if stream_meta and stream_meta.last_data_time else None,
                'TotalPackets': stream_meta.total_packets if stream_meta else 0,
            }
        )
    return jsonify(Success=True, Message='ok', Data=rows)


@device_registry_bp.route('/createManualDevice', methods=['POST'])
@jwt_required
def create_manual_device():
    data = request.get_json(silent=True) or {}
    name = (data.get('Name') or '').strip()
    description = (data.get('Description') or '').strip()
    if not name:
        return jsonify(Success=False, Message='Name required')

    business_device_id = f"manual-{uuid.uuid4().hex[:16]}"
    stream_id = f"stream-{uuid.uuid4().hex[:24]}"
    device = Device(
        source_type='manual',
        business_device_id=business_device_id,
        hardware_id=None,
        name=name,
        description=description,
        is_manual_created=True,
        is_active=True,
    )
    db.session.add(device)
    db.session.flush()

    binding = DeviceBinding(
        user_id=g.jwt_user_id,
        device_id=device.id,
        binding_source='manual',
        is_owner=True,
        can_view=True,
        can_measure=True,
        can_delete=True,
        can_download=True,
    )
    stream_meta = DeviceStreamMeta(
        device_id=device.id,
        stream_id=stream_id,
        first_data_time=None,
        last_data_time=None,
        total_packets=0,
    )
    db.session.add(binding)
    db.session.add(stream_meta)
    db.session.commit()
    return jsonify(
        Success=True,
        Message='manual device created',
        Data={
            'BusinessDeviceId': business_device_id,
            'StreamId': stream_id,
            'Name': name,
            'SourceType': 'manual',
        },
    )


@device_registry_bp.route('/bindRelay', methods=['POST'])
@jwt_required
def bind_relay():
    data = request.get_json(silent=True) or {}
    hardware_id = (data.get('HardwareId') or '').strip()
    name = (data.get('Name') or '').strip() or 'Relay Device'
    if not hardware_id:
        return jsonify(Success=False, Message='HardwareId required')

    device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
    if not device:
        device = Device(
            source_type='relay',
            business_device_id=f"relay-{uuid.uuid4().hex[:16]}",
            hardware_id=hardware_id,
            name=name,
            description='Bound from relay hardware',
            is_manual_created=False,
            is_active=True,
        )
        db.session.add(device)
        db.session.flush()
        db.session.add(
            DeviceStreamMeta(
                device_id=device.id,
                stream_id=f"stream-{uuid.uuid4().hex[:24]}",
                # 修改时间：2026-05-31  修改原因：绑定时尚无数据，不应提前写入首包/末包时间
                first_data_time=None,
                last_data_time=None,
                total_packets=0,
            )
        )

    # 修改时间：2026-05-28  修改原因：同一硬件ID只能被一个账户绑定，防止多账户重复绑定同一设备
    other_binding = DeviceBinding.query.filter(
        DeviceBinding.device_id == device.id,
        DeviceBinding.is_deleted == False,
        DeviceBinding.user_id != g.jwt_user_id,
    ).first()
    if other_binding:
        from models.user import User as _User
        bound_user = _User.query.filter_by(id=other_binding.user_id, is_deleted=False).first()
        bound_name = bound_user.login_name if bound_user else '其他用户'
        return jsonify(Success=False, Message=f'该设备已被账户 [{bound_name}] 绑定，每台设备只能绑定一个账户，请联系管理员')

    existed_binding = DeviceBinding.query.filter_by(
        user_id=g.jwt_user_id, device_id=device.id, is_deleted=False
    ).first()
    if not existed_binding:
        db.session.add(
            DeviceBinding(
                user_id=g.jwt_user_id,
                device_id=device.id,
                binding_source='relay',
                is_owner=True,
                can_view=True,
                can_measure=True,
                can_delete=True,
                can_download=True,
            )
        )
    db.session.commit()
    return jsonify(
        Success=True,
        Message='relay bound',
        Data={
            'BusinessDeviceId': device.business_device_id,
            'HardwareId': device.hardware_id,
            'Name': device.name,
            'SourceType': device.source_type,
        },
    )


# 修改时间：2026-05-28  修改原因：WPF本地设备登录后同步到服务器，幂等接口（同一local_device_id只建一个）
@device_registry_bp.route('/syncLocalDevice', methods=['POST'])
@jwt_required
def sync_local_device():
    """
    WPF客户端本地设备同步上服务器（幂等）。
    传入 LocalDeviceId（本地GUID）和 Name。
    若已存在则直接返回已有的 BusinessDeviceId；否则新建并绑定给当前用户。
    """
    data = request.get_json(silent=True) or {}
    local_device_id = (data.get('LocalDeviceId') or '').strip()
    name = (data.get('Name') or '').strip()
    description = (data.get('Description') or '').strip()

    if not local_device_id:
        return jsonify(Success=False, Message='LocalDeviceId is required'), 400
    if not name:
        return jsonify(Success=False, Message='Name is required'), 400

    # 查找是否已经存在
    existing_device = Device.query.filter_by(local_device_id=local_device_id, is_deleted=False).first()
    if existing_device:
        # 确保当前用户有绑定
        binding = DeviceBinding.query.filter_by(
            user_id=g.jwt_user_id, device_id=existing_device.id, is_deleted=False
        ).first()
        if not binding:
            # 该设备已被其他用户创建，当前用户无权
            return jsonify(Success=False, Message='该本地设备ID已被其他账户同步，不可重复绑定'), 403
        return jsonify(
            Success=True,
            Message='already synced',
            Data={
                'BusinessDeviceId': existing_device.business_device_id,
                'Name': existing_device.name,
                'SourceType': existing_device.source_type,
                'IsNew': False,
            },
        )

    # 新建设备
    business_device_id = f"wpf-{uuid.uuid4().hex[:20]}"
    stream_id = f"stream-{uuid.uuid4().hex[:24]}"
    device = Device(
        source_type='manual',
        business_device_id=business_device_id,
        hardware_id=None,
        name=name,
        description=description or f'WPF本地设备 [{local_device_id[:8]}]',
        is_manual_created=True,
        is_active=True,
        local_device_id=local_device_id,
    )
    db.session.add(device)
    db.session.flush()

    binding = DeviceBinding(
        user_id=g.jwt_user_id,
        device_id=device.id,
        binding_source='wpf_sync',
        is_owner=True,
        can_view=True,
        can_measure=True,
        can_delete=True,
        can_download=True,
    )
    stream_meta = DeviceStreamMeta(
        device_id=device.id,
        stream_id=stream_id,
        first_data_time=None,
        last_data_time=None,
        total_packets=0,
    )
    db.session.add(binding)
    db.session.add(stream_meta)
    db.session.commit()

    return jsonify(
        Success=True,
        Message='local device synced',
        Data={
            'BusinessDeviceId': business_device_id,
            'Name': name,
            'SourceType': 'manual',
            'IsNew': True,
        },
    )

