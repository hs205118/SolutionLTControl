import uuid
from datetime import datetime, timezone
from flask import Blueprint, request, jsonify, g, current_app
from sqlalchemy import or_
from extensions import db
from models.device import Device, DeviceBinding, DeviceShareInvitation, DeviceStreamMeta
from models.user import User
from i18n import device_message
from membership.service import revoke_stale_auto_bind_grants
from utils import jwt_required
from data_quota import get_local_serial_sync_limit

device_registry_bp = Blueprint('device_registry', __name__)


def _schema_columns(table_name: str):
    try:
        from sqlalchemy import inspect
        return [c['name'] for c in inspect(db.engine).get_columns(table_name)]
    except Exception as exc:
        return [f'<inspect failed: {exc}>']


def _log_device_registry_exception(action: str, exc: Exception, **context):
    current_app.logger.exception(
        '%s failed context=%s error=%s devices_cols=%s device_bindings_cols=%s stream_meta_cols=%s',
        action,
        context,
        exc,
        _schema_columns('devices'),
        _schema_columns('device_bindings'),
        _schema_columns('device_stream_meta'),
    )


def _get_current_user():
    return User.query.filter_by(id=g.jwt_user_id, is_deleted=False).first()


# 修改时间：2026-06-01  修改原因：补充设备授权管理辅助方法，统一 owner 校验与权限序列化
def _get_owned_device_or_none(business_device_id: str):
    device = Device.query.filter_by(business_device_id=business_device_id, is_deleted=False).first()
    if not device:
        return None, None
    owner_binding = DeviceBinding.query.filter_by(
        user_id=g.jwt_user_id,
        device_id=device.id,
        is_deleted=False,
        is_owner=True,
    ).first()
    return device, owner_binding


def _serialize_permission(binding: DeviceBinding):
    user = binding.user
    return {
        'UserId': binding.user_id,
        'LoginName': user.login_name if user else '',
        'Email': user.email if user else '',
        'IsOwner': binding.is_owner,
        'CanView': binding.can_view,
        'CanMeasure': binding.can_measure,
        'CanDelete': binding.can_delete,
        'CanDownload': binding.can_download,
        'Permissions': [
            permission for permission, enabled in (
                ('view', binding.can_view),
                ('measure', binding.can_measure),
                ('download', binding.can_download),
                ('delete', binding.can_delete),
            )
            if enabled
        ],
        'GrantedAt': binding.create_date_time.isoformat() if binding.create_date_time else None,
    }


def _resolve_permissions(data):
    permissions = data.get('Permissions')
    if isinstance(permissions, list):
        normalized = {str(item).strip().lower() for item in permissions if str(item).strip()}
        return {
            'can_view': 'view' in normalized,
            'can_measure': 'measure' in normalized,
            'can_download': 'download' in normalized,
            'can_delete': 'delete' in normalized,
        }

    return {
        'can_view': bool(data.get('CanView', True)),
        'can_measure': bool(data.get('CanMeasure', False)),
        'can_download': bool(data.get('CanDownload', False)),
        'can_delete': bool(data.get('CanDelete', False)),
    }


def _normalize_connection_type(data):
    value = (
        data.get('ConnectionType')
        or data.get('TransportType')
        or data.get('DeviceType')
        or data.get('SourceConnectionType')
        or ''
    )
    value = str(value).strip().lower()
    if value in {'ble', 'bluetooth', 'bluetoothclient', 'bluetooth_client', '蓝牙'}:
        return 'bluetooth'
    if value in {'serial', 'com', 'port', '串口', 'windows_serial', 'win_serial'}:
        return 'serial'
    return value or 'serial'


def _is_bluetooth_connection(connection_type: str) -> bool:
    return (connection_type or '').strip().lower() == 'bluetooth'


def _count_synced_local_serial_devices(user_id: int) -> int:
    # 修改时间：2026-07-06  修改原因：本地串口配置同步名额需要随远程删除实时释放；每次创建配置前只统计设备配置数量，不统计采集数据。
    return (
        db.session.query(db.func.count(Device.id))
        .join(DeviceBinding, DeviceBinding.device_id == Device.id)
        .filter(
            DeviceBinding.user_id == user_id,
            DeviceBinding.is_deleted == False,
            Device.is_deleted == False,
            Device.local_device_id.isnot(None),
            or_(Device.connection_type.is_(None), Device.connection_type != 'bluetooth'),
        )
        .scalar()
    ) or 0


# 修改时间：2026-06-01  修改原因：为 WPF 桌面端补充 Bearer Token 可用的共享邀请/共享关系序列化结果
def _serialize_share_invitation(invitation: DeviceShareInvitation):
    device = invitation.device
    from_user = invitation.from_user
    return {
        'InviteId': invitation.id,
        'Status': invitation.status,
        'BusinessDeviceId': device.business_device_id if device else '',
        'DeviceName': device.name if device else '',
        'HardwareId': device.hardware_id if device else '',
        'FromUserId': invitation.from_user_id,
        'FromLoginName': from_user.login_name if from_user else '',
        'FromRealName': (from_user.real_name or from_user.login_name) if from_user else '',
        'Time': invitation.create_date_time.strftime('%Y-%m-%d %H:%M') if invitation.create_date_time else '',
    }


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
    current_app.logger.info(
        'createManualDevice start user_id=%s remote=%s name=%s description_len=%s payload_keys=%s',
        getattr(g, 'jwt_user_id', None),
        request.remote_addr,
        name or '<empty>',
        len(description),
        sorted(data.keys()),
    )
    if not name:
        current_app.logger.warning(
            'createManualDevice rejected: missing Name user_id=%s remote=%s payload=%s',
            getattr(g, 'jwt_user_id', None),
            request.remote_addr,
            data,
        )
        return jsonify(Success=False, Message='Name required')

    try:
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
        revoke_stale_auto_bind_grants(device.id)
        db.session.commit()
        current_app.logger.info(
            'createManualDevice success user_id=%s device_id=%s business_device_id=%s stream_id=%s',
            g.jwt_user_id,
            device.id,
            business_device_id,
            stream_id,
        )
        return jsonify(
            Success=True,
            Message='manual device created. Please activate this device before receiving data.',
            Data={
                'BusinessDeviceId': business_device_id,
                'StreamId': stream_id,
                'Name': name,
                'SourceType': 'manual',
            },
        )
    except Exception as exc:
        db.session.rollback()
        _log_device_registry_exception(
            'createManualDevice',
            exc,
            user_id=getattr(g, 'jwt_user_id', None),
            remote=request.remote_addr,
            name=name,
            description_len=len(description),
        )
        return jsonify(Success=False, Message=f'Create manual device failed: {exc}'), 500


@device_registry_bp.route('/bindRelay', methods=['POST'])
@jwt_required
def bind_relay():
    data = request.get_json(silent=True) or {}
    hardware_id = (data.get('HardwareId') or '').strip()
    name = (data.get('Name') or '').strip() or 'Relay Device'
    current_app.logger.info(
        'bindRelay start user_id=%s remote=%s hardware_id=%s name=%s payload_keys=%s',
        getattr(g, 'jwt_user_id', None),
        request.remote_addr,
        hardware_id or '<empty>',
        name,
        sorted(data.keys()),
    )
    if not hardware_id:
        current_app.logger.warning(
            'bindRelay rejected: missing HardwareId user_id=%s remote=%s payload=%s',
            getattr(g, 'jwt_user_id', None),
            request.remote_addr,
            data,
        )
        return jsonify(Success=False, Message='HardwareId required')

    try:
        device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
        current_app.logger.info(
            'bindRelay device lookup user_id=%s hardware_id=%s found=%s device_id=%s business_device_id=%s',
            g.jwt_user_id,
            hardware_id,
            bool(device),
            device.id if device else None,
            device.business_device_id if device else None,
        )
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
            current_app.logger.info(
                'bindRelay created device user_id=%s hardware_id=%s device_id=%s business_device_id=%s',
                g.jwt_user_id,
                hardware_id,
                device.id,
                device.business_device_id,
            )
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
            bound_name = bound_user.login_name if bound_user else 'another user'
            current_app.logger.warning(
                'bindRelay rejected: already bound hardware_id=%s device_id=%s request_user_id=%s bound_user_id=%s bound_login=%s',
                hardware_id,
                device.id,
                g.jwt_user_id,
                other_binding.user_id,
                bound_name,
            )
            return jsonify(Success=False, Message=device_message('device.already_bound', account=bound_name))

        existed_binding = DeviceBinding.query.filter_by(
            user_id=g.jwt_user_id, device_id=device.id, is_deleted=False
        ).first()
        current_app.logger.info(
            'bindRelay binding lookup user_id=%s device_id=%s existed=%s binding_id=%s',
            g.jwt_user_id,
            device.id,
            bool(existed_binding),
            existed_binding.id if existed_binding else None,
        )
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
        revoke_stale_auto_bind_grants(device.id)
        db.session.commit()
        current_app.logger.info(
            'bindRelay success user_id=%s hardware_id=%s device_id=%s business_device_id=%s existed_binding=%s',
            g.jwt_user_id,
            hardware_id,
            device.id,
            device.business_device_id,
            bool(existed_binding),
        )
        return jsonify(
            Success=True,
            Message='relay bound. Please activate this device before receiving data.',
            Data={
                'BusinessDeviceId': device.business_device_id,
                'HardwareId': device.hardware_id,
                'Name': device.name,
                'SourceType': device.source_type,
            },
        )
    except Exception as exc:
        db.session.rollback()
        current_app.logger.exception(
            'bindRelay failed user_id=%s remote=%s hardware_id=%s name=%s error=%s devices_cols=%s device_bindings_cols=%s stream_meta_cols=%s',
            getattr(g, 'jwt_user_id', None),
            request.remote_addr,
            hardware_id,
            name,
            exc,
            _schema_columns('devices'),
            _schema_columns('device_bindings'),
            _schema_columns('device_stream_meta'),
        )
        return jsonify(Success=False, Message=f'Bind relay failed: {exc}'), 500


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
    connection_type = _normalize_connection_type(data)
    current_app.logger.info(
        'syncLocalDevice start user_id=%s remote=%s local_device_id=%s name=%s description_len=%s payload_keys=%s',
        getattr(g, 'jwt_user_id', None),
        request.remote_addr,
        local_device_id or '<empty>',
        name or '<empty>',
        len(description),
        sorted(data.keys()),
    )

    if not local_device_id:
        current_app.logger.warning(
            'syncLocalDevice rejected: missing LocalDeviceId user_id=%s remote=%s payload=%s',
            getattr(g, 'jwt_user_id', None),
            request.remote_addr,
            data,
        )
        return jsonify(Success=False, Message='LocalDeviceId is required'), 400
    if not name:
        current_app.logger.warning(
            'syncLocalDevice rejected: missing Name user_id=%s remote=%s local_device_id=%s',
            getattr(g, 'jwt_user_id', None),
            request.remote_addr,
            local_device_id,
        )
        return jsonify(Success=False, Message='Name is required'), 400

    try:
        # 查找是否已经存在
        existing_device = Device.query.filter_by(local_device_id=local_device_id, is_deleted=False).first()
        current_app.logger.info(
            'syncLocalDevice lookup user_id=%s local_device_id=%s found=%s device_id=%s business_device_id=%s',
            g.jwt_user_id,
            local_device_id,
            bool(existing_device),
            existing_device.id if existing_device else None,
            existing_device.business_device_id if existing_device else None,
        )
        if existing_device:
            # 确保当前用户有绑定
            binding = DeviceBinding.query.filter_by(
                user_id=g.jwt_user_id, device_id=existing_device.id, is_deleted=False
            ).first()
            if not binding:
                # 该设备已被其他用户创建，当前用户无权
                current_app.logger.warning(
                    'syncLocalDevice rejected: local id belongs to another user user_id=%s local_device_id=%s device_id=%s',
                    g.jwt_user_id,
                    local_device_id,
                    existing_device.id,
                )
                return jsonify(Success=False, Message=device_message('device.local_id_already_synced')), 403
            if not existing_device.connection_type and connection_type:
                # 修改时间：2026-07-06  修改原因：旧库已同步本地设备可能没有连接类型；客户端再次同步时补齐，避免蓝牙配置被误计入串口同步名额。
                existing_device.connection_type = connection_type
                db.session.commit()
            current_app.logger.info(
                'syncLocalDevice success already synced user_id=%s local_device_id=%s device_id=%s binding_id=%s',
                g.jwt_user_id,
                local_device_id,
                existing_device.id,
                binding.id,
            )
            return jsonify(
                Success=True,
                Message='already synced',
                Data={
                    'BusinessDeviceId': existing_device.business_device_id,
                    'Name': existing_device.name,
                    'SourceType': existing_device.source_type,
                    'ConnectionType': existing_device.connection_type or connection_type,
                    'IsNew': False,
                },
            )

        limit = get_local_serial_sync_limit(g.jwt_user_id)
        if limit > 0 and not _is_bluetooth_connection(connection_type):
            used = _count_synced_local_serial_devices(g.jwt_user_id)
            if used >= limit:
                return jsonify(
                    Success=False,
                    Message=f'本地串口配置同步数量已达到上限 {limit}，请先删除远程配置后再同步。',
                    Code='LOCAL_SERIAL_SYNC_LIMIT_EXCEEDED',
                    Limit=limit,
                    Used=used,
                ), 409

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
            connection_type=connection_type,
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
        revoke_stale_auto_bind_grants(device.id)
        db.session.commit()
        current_app.logger.info(
            'syncLocalDevice success created user_id=%s local_device_id=%s device_id=%s business_device_id=%s stream_id=%s',
            g.jwt_user_id,
            local_device_id,
            device.id,
            business_device_id,
            stream_id,
        )

        return jsonify(
            Success=True,
            Message='local device synced. Please activate this device before receiving data.',
            Data={
                'BusinessDeviceId': business_device_id,
                'Name': name,
                'SourceType': 'manual',
                'ConnectionType': connection_type,
                'IsNew': True,
            },
        )
    except Exception as exc:
        db.session.rollback()
        _log_device_registry_exception(
            'syncLocalDevice',
            exc,
            user_id=getattr(g, 'jwt_user_id', None),
            remote=request.remote_addr,
            local_device_id=local_device_id,
            name=name,
            description_len=len(description),
        )
        return jsonify(Success=False, Message=f'Sync local device failed: {exc}'), 500


# 修改时间：2026-06-01  修改原因：补充设备授权管理主路接口，统一到 deviceRegistry 模块
@device_registry_bp.route('/grantAccess', methods=['POST'])
@jwt_required
def grant_access():
    data = request.get_json(silent=True) or {}
    business_device_id = (data.get('DeviceId') or data.get('BusinessDeviceId') or '').strip()
    target_email = (data.get('TargetEmail') or data.get('Email') or '').strip().lower()
    if not business_device_id or not target_email:
        return jsonify(Success=False, Message='DeviceId/BusinessDeviceId and TargetEmail/Email required'), 400

    device, owner_binding = _get_owned_device_or_none(business_device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found'), 404
    if not owner_binding:
        return jsonify(Success=False, Message='only device owner can grant access'), 403

    target_user = User.query.filter_by(email=target_email, is_deleted=False).first()
    if not target_user:
        return jsonify(Success=False, Message='user not found'), 404
    if target_user.id == g.jwt_user_id:
        return jsonify(Success=False, Message='cannot grant access to device owner'), 400

    permissions = _resolve_permissions(data)
    binding = DeviceBinding.query.filter_by(
        user_id=target_user.id,
        device_id=device.id,
        is_deleted=False,
    ).first()
    if not binding:
        binding = DeviceBinding(
            user_id=target_user.id,
            device_id=device.id,
            binding_source='grant',
            is_owner=False,
        )
        db.session.add(binding)

    binding.can_view = permissions['can_view']
    binding.can_measure = permissions['can_measure']
    binding.can_download = permissions['can_download']
    binding.can_delete = permissions['can_delete']
    binding.is_owner = False
    db.session.commit()

    return jsonify(
        Success=True,
        Message='access granted',
        Data={
            'BusinessDeviceId': business_device_id,
            'Permission': _serialize_permission(binding),
        },
    ), 201


# 修改时间：2026-06-01  修改原因：补充设备授权列表接口，供桌面端与测试计划回归验证使用
@device_registry_bp.route('/devicePermissions/<business_device_id>', methods=['GET'])
@jwt_required
def device_permissions(business_device_id):
    device, owner_binding = _get_owned_device_or_none(business_device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found'), 404
    if not owner_binding:
        return jsonify(Success=False, Message='only device owner can view permissions'), 403

    bindings = (
        DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False)
        .order_by(DeviceBinding.is_owner.desc(), DeviceBinding.create_date_time.asc())
        .all()
    )
    return jsonify(
        Success=True,
        Message='ok',
        Data=[_serialize_permission(binding) for binding in bindings],
    )


# 修改时间：2026-06-01  修改原因：补充设备授权撤销接口，便于回收共享权限并支撑导出鉴权测试
@device_registry_bp.route('/revokeAccess/<business_device_id>/<int:target_user_id>', methods=['DELETE'])
@jwt_required
def revoke_access(business_device_id, target_user_id):
    device, owner_binding = _get_owned_device_or_none(business_device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found'), 404
    if not owner_binding:
        return jsonify(Success=False, Message='only device owner can revoke access'), 403
    if target_user_id == g.jwt_user_id:
        return jsonify(Success=False, Message='cannot revoke owner access'), 400

    binding = DeviceBinding.query.filter_by(
        user_id=target_user_id,
        device_id=device.id,
        is_deleted=False,
    ).first()
    if not binding:
        return jsonify(Success=False, Message='permission not found'), 404

    binding.is_deleted = True
    binding.update_by = g.jwt_user_id
    binding.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(Success=True, Message='access revoked')


# 修改时间：2026-06-01  修改原因：补充 JWT 版共享关系接口，供 WPF 用户中心查看“当前共享关系”与待处理邀请
@device_registry_bp.route('/deviceShareRelations/<business_device_id>', methods=['GET'])
@jwt_required
def device_share_relations(business_device_id):
    device, owner_binding = _get_owned_device_or_none(business_device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found'), 404
    if not owner_binding:
        return jsonify(Success=False, Message='only device owner can view share relations'), 403

    shared_bindings = (
        DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False, is_owner=False)
        .order_by(DeviceBinding.create_date_time.asc())
        .all()
    )
    pending_invitations = (
        DeviceShareInvitation.query.filter_by(device_id=device.id, status='pending', is_deleted=False)
        .order_by(DeviceShareInvitation.create_date_time.desc())
        .all()
    )
    return jsonify(
        Success=True,
        Message='ok',
        Data={
            'BusinessDeviceId': business_device_id,
            'SharedUsers': [_serialize_permission(binding) for binding in shared_bindings],
            'PendingInvitations': [_serialize_share_invitation(invitation) for invitation in pending_invitations],
        },
    )


# 修改时间：2026-06-01  修改原因：补充 JWT 版解除共享接口，供 WPF 在“当前共享关系”中一键解除共享用户
@device_registry_bp.route('/deviceShareRelations/<business_device_id>/sharedUsers/<int:target_user_id>', methods=['DELETE'])
@jwt_required
def revoke_shared_user_relation(business_device_id, target_user_id):
    device, owner_binding = _get_owned_device_or_none(business_device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found'), 404
    if not owner_binding:
        return jsonify(Success=False, Message='only device owner can revoke shared users'), 403

    binding = DeviceBinding.query.filter_by(
        user_id=target_user_id,
        device_id=device.id,
        is_owner=False,
        is_deleted=False,
    ).first()
    if not binding:
        return jsonify(Success=False, Message='shared relation not found'), 404

    binding.is_deleted = True
    binding.update_by = g.jwt_user_id
    binding.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(Success=True, Message='shared user revoked')


# 修改时间：2026-06-01  修改原因：补充 JWT 版撤回邀请接口，供 WPF 在“当前共享关系”中一键撤回待处理邀请
@device_registry_bp.route('/deviceShareRelations/<business_device_id>/pendingInvitations/<int:invite_id>/cancel', methods=['POST'])
@jwt_required
def cancel_pending_share_invitation(business_device_id, invite_id):
    device, owner_binding = _get_owned_device_or_none(business_device_id)
    if not device:
        return jsonify(Success=False, Message='Device not found'), 404
    if not owner_binding:
        return jsonify(Success=False, Message='only device owner can cancel pending invitations'), 403

    invitation = DeviceShareInvitation.query.filter_by(
        id=invite_id,
        device_id=device.id,
        status='pending',
        is_deleted=False,
    ).first()
    if not invitation:
        return jsonify(Success=False, Message='pending invitation not found'), 404

    invitation.status = 'cancelled'
    invitation.update_by = g.jwt_user_id
    invitation.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(Success=True, Message='pending invitation cancelled')


# 修改时间：2026-06-01  修改原因：补充 JWT 版共享邀请列表接口，供 WPF 用户中心查看并处理收到的分享邀请
@device_registry_bp.route('/shareInvitations', methods=['GET'])
@jwt_required
def share_invitations():
    invitations = (
        DeviceShareInvitation.query.filter_by(to_user_id=g.jwt_user_id, is_deleted=False)
        .filter(DeviceShareInvitation.status.in_(['pending', 'accepted', 'rejected']))
        .order_by(DeviceShareInvitation.create_date_time.desc())
        .all()
    )
    return jsonify(
        Success=True,
        Message='ok',
        Data=[_serialize_share_invitation(invitation) for invitation in invitations],
    )


# 修改时间：2026-06-01  修改原因：补充 JWT 版接受共享邀请接口，便于 WPF 端直接处理收到的邀请
@device_registry_bp.route('/shareInvitations/<int:invite_id>/accept', methods=['POST'])
@jwt_required
def accept_share_invitation(invite_id):
    invitation = DeviceShareInvitation.query.filter_by(
        id=invite_id,
        to_user_id=g.jwt_user_id,
        status='pending',
        is_deleted=False,
    ).first()
    if not invitation:
        return jsonify(Success=False, Message='invitation not found or already processed'), 404

    binding = DeviceBinding.query.filter_by(
        user_id=g.jwt_user_id,
        device_id=invitation.device_id,
        is_deleted=False,
    ).first()
    if not binding:
        binding = DeviceBinding(
            user_id=g.jwt_user_id,
            device_id=invitation.device_id,
            binding_source='share',
            is_owner=False,
            can_view=True,
            can_measure=False,
            can_delete=False,
            can_download=True,
        )
        db.session.add(binding)

    invitation.status = 'accepted'
    invitation.update_by = g.jwt_user_id
    invitation.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(Success=True, Message='share invitation accepted')


# 修改时间：2026-06-01  修改原因：补充 JWT 版拒绝共享邀请接口，便于 WPF 端直接处理收到的邀请
@device_registry_bp.route('/shareInvitations/<int:invite_id>/reject', methods=['POST'])
@jwt_required
def reject_share_invitation(invite_id):
    invitation = DeviceShareInvitation.query.filter_by(
        id=invite_id,
        to_user_id=g.jwt_user_id,
        status='pending',
        is_deleted=False,
    ).first()
    if not invitation:
        return jsonify(Success=False, Message='invitation not found or already processed'), 404

    invitation.status = 'rejected'
    invitation.update_by = g.jwt_user_id
    invitation.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(Success=True, Message='share invitation rejected')
