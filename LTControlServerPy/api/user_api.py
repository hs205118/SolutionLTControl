from datetime import datetime, timezone
from flask import Blueprint, jsonify, g

from extensions import db
from models.data import (
    DataCollectionRecord,
    DataCollectionPacket,
    RawDataCollectionRecord,
    RawDataCollectionPacket,
    DataInspectionRecord,
    DataInspectionPoint,
    DataInspectionPacket,
)
from models.device import (
    DeviceBinding,
    DeviceShareInvitation,
    BillingOrder,
)
from models.log import SyncLog, LoginLog, PageView
from models.membership import UserMembership, MembershipRecord
from models.user import User, UserRole
from utils import jwt_required

user_api_bp = Blueprint('user_api', __name__)


@user_api_bp.route('/profile', methods=['GET'])
@jwt_required
def profile():
    return jsonify(UserId=g.jwt_user_id, UserName=g.jwt_user_name)


@user_api_bp.route('/deleteAccount', methods=['POST'])
@jwt_required
def delete_account():
    # 修改时间：2026-06-04  修改原因：满足 Apple Guideline 5.1.1(v)，提供用户自助删除账号能力
    user = User.query.filter_by(id=g.jwt_user_id, is_deleted=False).first()
    if not user:
        return jsonify(Success=False, Message='用户不存在或已删除'), 404

    # 为避免误删管理员账号，后台管理员账号不允许在 APP 端自助删除
    if user.is_admin:
        return jsonify(Success=False, Message='管理员账号不支持在客户端删除'), 403

    now = datetime.now(timezone.utc)

    try:
        user_code = user.login_name

        # 1) 软删除用户主表与角色关系
        user.is_deleted = True
        user.status = 3
        user.update_date_time = now

        for ur in UserRole.query.filter_by(user_id=user.id, is_deleted=False).all():
            ur.is_deleted = True
            ur.update_date_time = now

        # 2) 软删除数据同步主数据（按 user_code）
        collection_records = DataCollectionRecord.query.filter_by(
            user_code=user_code, is_deleted=False
        ).all()
        collection_uids = [r.uid for r in collection_records]
        for r in collection_records:
            r.is_deleted = True
            r.update_date_time = now
        if collection_uids:
            for p in DataCollectionPacket.query.filter(
                DataCollectionPacket.data_collection_record_uid.in_(collection_uids),
                DataCollectionPacket.is_deleted == False,  # noqa: E712
            ).all():
                p.is_deleted = True
                p.update_date_time = now

        raw_records = RawDataCollectionRecord.query.filter_by(
            user_code=user_code, is_deleted=False
        ).all()
        raw_uids = [r.uid for r in raw_records]
        for r in raw_records:
            r.is_deleted = True
            r.update_date_time = now
        if raw_uids:
            for p in RawDataCollectionPacket.query.filter(
                RawDataCollectionPacket.raw_data_collection_record_uid.in_(raw_uids),
                RawDataCollectionPacket.is_deleted == False,  # noqa: E712
            ).all():
                p.is_deleted = True
                p.update_date_time = now

        inspection_records = DataInspectionRecord.query.filter_by(
            user_code=user_code, is_deleted=False
        ).all()
        inspection_uids = [r.uid for r in inspection_records]
        for r in inspection_records:
            r.is_deleted = True
            r.update_date_time = now

        inspection_points = []
        if inspection_uids:
            inspection_points = DataInspectionPoint.query.filter(
                DataInspectionPoint.data_inspection_record_uid.in_(inspection_uids),
                DataInspectionPoint.is_deleted == False,  # noqa: E712
            ).all()
            for p in inspection_points:
                p.is_deleted = True
                p.update_date_time = now

        point_uids = [p.uid for p in inspection_points]
        if point_uids:
            for pkt in DataInspectionPacket.query.filter(
                DataInspectionPacket.data_inspection_point_uid.in_(point_uids),
                DataInspectionPacket.is_deleted == False,  # noqa: E712
            ).all():
                pkt.is_deleted = True
                pkt.update_date_time = now

        # 3) 软删除设备绑定与分享关系
        for b in DeviceBinding.query.filter_by(user_id=user.id, is_deleted=False).all():
            b.is_deleted = True
            b.update_date_time = now

        for inv in DeviceShareInvitation.query.filter(
            (DeviceShareInvitation.from_user_id == user.id)
            | (DeviceShareInvitation.to_user_id == user.id),
            DeviceShareInvitation.is_deleted == False,  # noqa: E712
        ).all():
            inv.is_deleted = True
            inv.update_date_time = now

        # 4) 软删除会员与订单数据
        for m in UserMembership.query.filter_by(user_id=user.id, is_deleted=False).all():
            m.is_deleted = True
            m.update_date_time = now

        for mr in MembershipRecord.query.filter_by(user_id=user.id, is_deleted=False).all():
            mr.is_deleted = True
            mr.update_date_time = now

        for bo in BillingOrder.query.filter_by(user_id=user.id, is_deleted=False).all():
            bo.is_deleted = True
            bo.update_date_time = now

        # 5) 软删除日志侧用户记录
        for s in SyncLog.query.filter_by(user_name=user_code, is_deleted=False).all():
            s.is_deleted = True
            s.update_date_time = now

        for l in LoginLog.query.filter_by(login_name=user_code, is_deleted=False).all():
            l.is_deleted = True
            l.update_date_time = now

        for pv in PageView.query.filter_by(login_name=user_code, is_deleted=False).all():
            pv.is_deleted = True
            pv.update_date_time = now

        db.session.commit()
        return jsonify(Success=True, Message='账号删除成功')
    except Exception as e:
        db.session.rollback()
        return jsonify(Success=False, Message=f'删除账号失败: {str(e)}'), 500
