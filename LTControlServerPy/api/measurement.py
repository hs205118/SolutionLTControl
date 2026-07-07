import csv
import io
from datetime import datetime, timezone
from flask import Blueprint, jsonify, g, request, Response
from extensions import db
from models.device import Device, DeviceBinding, DeviceStreamMeta
from models.measurement import MeasurementData
from dashboard.realtime import notify_dashboard_users
from i18n import device_message
from membership.service import get_device_membership
from utils import jwt_required
from data_quota import SCOPE_REMOTE_COLLECTION, get_quota_decision, quota_error_payload

measurement_bp = Blueprint('measurement', __name__)
MAX_MEASUREMENT_UPLOAD_RECORDS = 1000


def _user_has_access(business_device_id: str, user_id: int):
    """Return (device, binding) if the user has access, else (None, None)."""
    device = Device.query.filter_by(
        business_device_id=business_device_id, is_deleted=False
    ).first()
    if not device:
        return None, None
    binding = DeviceBinding.query.filter_by(
        user_id=user_id, device_id=device.id, is_deleted=False
    ).first()
    if not binding:
        return None, None
    return device, binding


# 修改时间：2026-05-31  修改原因：统一处理可选 ISO 时间输入，避免时区混用导致查询行为异常
def _parse_iso_datetime(value: str):
    if not value:
        return None
    try:
        dt = datetime.fromisoformat(value.replace('Z', '+00:00'))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except (ValueError, TypeError):
        return None


@measurement_bp.route('/upload', methods=['POST'])
@jwt_required
def upload():
    body = request.get_json(silent=True) or {}
    business_device_id = body.get('BusinessDeviceId', '')
    measurements = body.get('Measurements', [])

    if not business_device_id:
        return jsonify(Success=False, Message='BusinessDeviceId is required'), 400
    if not measurements or not isinstance(measurements, list):
        return jsonify(Success=False, Message='Measurements array is required'), 400
    if len(measurements) > MAX_MEASUREMENT_UPLOAD_RECORDS:
        return jsonify(
            Success=False,
            Message=f'Measurements exceeds maximum batch size {MAX_MEASUREMENT_UPLOAD_RECORDS}',
            Code='BATCH_TOO_LARGE',
        ), 413

    device, binding = _user_has_access(business_device_id, g.jwt_user_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403
    # 修改时间：2026-05-31  修改原因：上传必须具备 can_measure 权限，防止被授权只读账号写入数据
    if not binding.can_measure:
        return jsonify(Success=False, Message='No measure permission'), 403

    # 修改时间：2026-06-12  修改原因：手机端直连上传改按设备级激活校验；管理员账户豁免检查
    from models.user import User
    _u = db.session.get(User, g.jwt_user_id)
    if not (_u and _u.is_admin):
        _mem = get_device_membership(device.id)
        if not _mem or not _mem.is_active:
            _ever = _mem and _mem.ever_activated
            msg = device_message('device.activation.expired' if _ever else 'device.activation.required')
            return jsonify(Success=False, Message=msg, Code='DEVICE_MEMBERSHIP_EXPIRED' if _ever else 'DEVICE_MEMBERSHIP_REQUIRED'), 403

    # 修改时间：2026-06-02  修改原因：检查上传频率限制，超过设定频率则拒绝并返回错误提示
    from upload_rate_limit import check_user_limit
    _allowed, _retry_ms = check_user_limit(g.jwt_user_id)
    if not _allowed:
        return jsonify(
            Success=False,
            Message=device_message('device.rate_limited', retry_ms=_retry_ms),
            Code='RATE_LIMITED',
            RetryAfterMs=_retry_ms
        ), 429

    # 修改时间：2026-07-06  修改原因：远程/直连采集按业务设备配置限制数据记录量；使用小时级统计缓存快速判断，避免每条数据入库前实时COUNT。
    quota_decision = get_quota_decision(
        SCOPE_REMOTE_COLLECTION,
        getattr(g, 'jwt_user_code', '') or '',
        getattr(g, 'jwt_user_id', None),
        business_device_id,
        device.name,
    )
    if not quota_decision.allowed:
        return jsonify(**quota_error_payload(quota_decision)), 409

    inserted = 0
    for m in measurements:
        if not isinstance(m, dict):
            return jsonify(Success=False, Message='Each measurement must be an object'), 400
        measured_at_str = m.get('MeasuredAt')
        measured_at = _parse_iso_datetime(measured_at_str) or datetime.now(timezone.utc)

        try:
            value = float(m.get('Value', 0))
            decimal_places = int(m.get('DecimalPlaces', 0))
        except (TypeError, ValueError):
            return jsonify(Success=False, Message='Invalid measurement numeric fields'), 400

        md = MeasurementData(
            device_id=device.id,
            business_device_id=business_device_id,
            device_code=m.get('DeviceCode'),
            unit_code=m.get('UnitCode'),
            value=value,
            show_value=m.get('ShowValue', ''),
            decimal_places=decimal_places,
            measured_at=measured_at,
            source='direct',
            raw_packet_hex=m.get('RawPacketHex'),
        )
        db.session.add(md)
        inserted += 1

    stream_meta = DeviceStreamMeta.query.filter_by(
        device_id=device.id, is_deleted=False
    ).first()
    if stream_meta:
        now = datetime.now(timezone.utc)
        stream_meta.last_data_time = now
        if not stream_meta.first_data_time:
            stream_meta.first_data_time = now
        stream_meta.total_packets = (stream_meta.total_packets or 0) + inserted

    db.session.commit()
    # 修改时间：2026-06-01  修改原因：数据入库后触发看板实时通知，打开页面即可实时刷新
    affected_user_ids = [
        b.user_id for b in DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False).all()
    ]
    notify_dashboard_users(affected_user_ids)
    return jsonify(Success=True, Message=f'{inserted} measurement(s) saved')


@measurement_bp.route('/stream/<business_device_id>', methods=['GET'])
@jwt_required
def stream(business_device_id):
    device, binding = _user_has_access(business_device_id, g.jwt_user_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403
    # 修改时间：2026-05-31  修改原因：读取流数据必须具备 can_view 权限
    if not binding.can_view:
        return jsonify(Success=False, Message='No view permission'), 403

    try:
        limit = min(max(1, int(request.args.get('limit', 500))), 2000)
        offset = max(0, int(request.args.get('offset', 0)))
    except ValueError:
        return jsonify(Success=False, Message='Invalid pagination params'), 400

    query = MeasurementData.query.filter_by(
        business_device_id=business_device_id, is_deleted=False
    )

    from_str = request.args.get('from')
    to_str = request.args.get('to')
    if from_str:
        from_dt = _parse_iso_datetime(from_str)
        if from_dt is not None:
            query = query.filter(MeasurementData.measured_at >= from_dt)
    if to_str:
        to_dt = _parse_iso_datetime(to_str)
        if to_dt is not None:
            query = query.filter(MeasurementData.measured_at <= to_dt)

    total_count = query.count()
    rows = (
        query.order_by(MeasurementData.measured_at.desc())
        .offset(offset)
        .limit(limit)
        .all()
    )

    data = []
    for r in rows:
        data.append({
            'Value': r.value,
            # 修改时间：2026-05-31  修改原因：兼容旧客户端字段命名（小写）
            'value': r.value,
            'ShowValue': r.show_value,
            'showValue': r.show_value,
            'DeviceCode': r.device_code,
            'deviceCode': r.device_code,
            'UnitCode': r.unit_code,
            'unitCode': r.unit_code,
            'DecimalPlaces': r.decimal_places,
            'decimalPlaces': r.decimal_places,
            'MeasuredAt': r.measured_at.isoformat() if r.measured_at else None,
            'measuredAt': r.measured_at.isoformat() if r.measured_at else None,
            'RawPacketHex': r.raw_packet_hex,
            'rawPacketHex': r.raw_packet_hex,
        })

    return jsonify(
        Success=True,
        Data=data,
        TotalCount=total_count,
        HasMore=(offset + limit < total_count),
    )


@measurement_bp.route('/export/<business_device_id>', methods=['GET'])
@jwt_required
def export(business_device_id):
    device, binding = _user_has_access(business_device_id, g.jwt_user_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403
    # 修改时间：2026-05-31  修改原因：导出需 can_download 权限，避免越权下载历史数据
    if not binding.can_download:
        return jsonify(Success=False, Message='No download permission'), 403

    query = MeasurementData.query.filter_by(
        business_device_id=business_device_id, is_deleted=False
    )

    from_str = request.args.get('from')
    to_str = request.args.get('to')
    if from_str:
        from_dt = _parse_iso_datetime(from_str)
        if from_dt is not None:
            query = query.filter(MeasurementData.measured_at >= from_dt)
    if to_str:
        to_dt = _parse_iso_datetime(to_str)
        if to_dt is not None:
            query = query.filter(MeasurementData.measured_at <= to_dt)

    rows = query.order_by(MeasurementData.measured_at.desc()).all()

    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(['MeasuredAt', 'Value', 'ShowValue', 'DeviceCode', 'UnitCode', 'DecimalPlaces'])
    for r in rows:
        writer.writerow([
            r.measured_at.isoformat() if r.measured_at else '',
            r.value,
            r.show_value or '',
            r.device_code or '',
            r.unit_code or '',
            r.decimal_places,
        ])

    output = buf.getvalue()
    buf.close()

    return Response(
        output,
        mimetype='text/csv',
        headers={
            'Content-Disposition': f'attachment; filename=measurements_{business_device_id}.csv',
        },
    )


# 修改时间：2026-05-31  修改原因：兼容旧客户端导出路径 /stream/<bid>/export
@measurement_bp.route('/stream/<business_device_id>/export', methods=['GET'])
@jwt_required
def export_legacy_path(business_device_id):
    return export(business_device_id)


@measurement_bp.route('/summary/<business_device_id>', methods=['GET'])
@jwt_required
def summary(business_device_id):
    device, binding = _user_has_access(business_device_id, g.jwt_user_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403

    query = MeasurementData.query.filter_by(
        business_device_id=business_device_id, is_deleted=False
    )

    total_count = query.count()
    if total_count == 0:
        return jsonify(
            Success=True,
            Data={
                'TotalCount': 0,
                'MinValue': None,
                'MaxValue': None,
                'AvgValue': None,
                'FirstTime': None,
                'LastTime': None,
            },
        )

    from sqlalchemy import func
    stats = db.session.query(
        func.min(MeasurementData.value),
        func.max(MeasurementData.value),
        func.avg(MeasurementData.value),
        func.min(MeasurementData.measured_at),
        func.max(MeasurementData.measured_at),
    ).filter(
        MeasurementData.business_device_id == business_device_id,
        MeasurementData.is_deleted == False,
    ).first()

    return jsonify(
        Success=True,
        Data={
            'TotalCount': total_count,
            'MinValue': stats[0],
            'MaxValue': stats[1],
            'AvgValue': round(stats[2], 4) if stats[2] is not None else None,
            'FirstTime': stats[3].isoformat() if stats[3] else None,
            'LastTime': stats[4].isoformat() if stats[4] else None,
        },
    )
