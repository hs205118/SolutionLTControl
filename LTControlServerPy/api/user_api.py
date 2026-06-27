from datetime import datetime, timezone
from flask import Blueprint, jsonify, g

from account_lifecycle import move_user_scoped_string_data
from extensions import db
from models.user import User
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
        original_user_code, deleted_user_code = user.mark_deleted(now)
        move_user_scoped_string_data(original_user_code, deleted_user_code, now)

        db.session.commit()
        return jsonify(Success=True, Message='账号删除成功')
    except Exception as e:
        db.session.rollback()
        return jsonify(Success=False, Message=f'删除账号失败: {str(e)}'), 500
