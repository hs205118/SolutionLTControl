import csv
import io
from datetime import datetime, timezone
from flask import Blueprint, jsonify, g, request, Response
from extensions import db
from models.device import Device, DeviceBinding, DeviceStreamMeta
from models.measurement import MeasurementData
# 修改时间：2026-05-30  修改原因：导入会员模型，上传前校验会员状态
from models.membership import UserMembership
from utils import jwt_required

measurement_bp = Blueprint('measurement', __name__)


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

    device, binding = _user_has_access(business_device_id, g.jwt_user_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403

    # 修改时间：2026-05-30  修改原因：直连上传前检查会员状态；管理员账户豁免检查
    from models.user import User
    _u = User.query.get(g.jwt_user_id)
    if not (_u and _u.is_admin):
        _mem = UserMembership.query.filter_by(user_id=g.jwt_user_id, is_deleted=False).first()
        if not _mem or not _mem.is_active:
            _ever = _mem and _mem.ever_activated
            msg = ('会员已过期，无法提交数据，请联系管理员续费'
                   if _ever else '尚未激活会员，无法提交数据，请联系管理员激活会员')
            return jsonify(Success=False, Message=msg, Code='MEMBERSHIP_EXPIRED' if _ever else 'MEMBERSHIP_REQUIRED'), 403

    inserted = 0
    for m in measurements:
        measured_at_str = m.get('MeasuredAt')
        if measured_at_str:
            try:
                ts = measured_at_str.replace('Z', '+00:00')
                measured_at = datetime.fromisoformat(ts)
                if measured_at.tzinfo is None:
                    measured_at = measured_at.replace(tzinfo=timezone.utc)
            except (ValueError, TypeError):
                measured_at = datetime.now(timezone.utc)
        else:
            measured_at = datetime.now(timezone.utc)

        md = MeasurementData(
            device_id=device.id,
            business_device_id=business_device_id,
            device_code=m.get('DeviceCode'),
            unit_code=m.get('UnitCode'),
            value=float(m.get('Value', 0)),
            show_value=m.get('ShowValue', ''),
            decimal_places=int(m.get('DecimalPlaces', 0)),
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
    return jsonify(Success=True, Message=f'{inserted} measurement(s) saved')


@measurement_bp.route('/stream/<business_device_id>', methods=['GET'])
@jwt_required
def stream(business_device_id):
    device, binding = _user_has_access(business_device_id, g.jwt_user_id)
    if not device:
        return jsonify(Success=False, Message='Device not found or no access'), 403

    limit = min(int(request.args.get('limit', 500)), 2000)
    offset = int(request.args.get('offset', 0))

    query = MeasurementData.query.filter_by(
        business_device_id=business_device_id, is_deleted=False
    )

    from_str = request.args.get('from')
    to_str = request.args.get('to')
    if from_str:
        try:
            from_dt = datetime.fromisoformat(from_str.replace('Z', '+00:00'))
            query = query.filter(MeasurementData.measured_at >= from_dt)
        except (ValueError, TypeError):
            pass
    if to_str:
        try:
            to_dt = datetime.fromisoformat(to_str.replace('Z', '+00:00'))
            query = query.filter(MeasurementData.measured_at <= to_dt)
        except (ValueError, TypeError):
            pass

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
            'ShowValue': r.show_value,
            'DeviceCode': r.device_code,
            'UnitCode': r.unit_code,
            'DecimalPlaces': r.decimal_places,
            'MeasuredAt': r.measured_at.isoformat() if r.measured_at else None,
            'RawPacketHex': r.raw_packet_hex,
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

    query = MeasurementData.query.filter_by(
        business_device_id=business_device_id, is_deleted=False
    )

    from_str = request.args.get('from')
    to_str = request.args.get('to')
    if from_str:
        try:
            from_dt = datetime.fromisoformat(from_str.replace('Z', '+00:00'))
            query = query.filter(MeasurementData.measured_at >= from_dt)
        except (ValueError, TypeError):
            pass
    if to_str:
        try:
            to_dt = datetime.fromisoformat(to_str.replace('Z', '+00:00'))
            query = query.filter(MeasurementData.measured_at <= to_dt)
        except (ValueError, TypeError):
            pass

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
