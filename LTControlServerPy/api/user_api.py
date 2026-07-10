from flask import Blueprint, current_app, jsonify, g, request

from account_lifecycle import hard_delete_user_account
from extensions import db
from models.user import User
from utils import jwt_required, verify_password

user_api_bp = Blueprint('user_api', __name__)


@user_api_bp.route('/profile', methods=['GET'])
@jwt_required
def profile():
    return jsonify(UserId=g.jwt_user_id, UserName=g.jwt_user_name)


@user_api_bp.route('/deleteAccount', methods=['POST'])
@jwt_required
def delete_account():
    # 修改时间：2026-07-01  修改原因：注销账号改为密码二次校验后硬删除账号及账号关联数据
    user = User.query.filter_by(id=g.jwt_user_id, is_deleted=False).first()
    if not user:
        return jsonify(Success=False, Message='用户不存在或已删除'), 404

    # 为避免误删管理员账号，后台管理员账号不允许在 APP 端自助删除
    if user.is_admin:
        return jsonify(Success=False, Message='管理员账号不支持在客户端删除'), 403

    data = request.get_json(silent=True) or {}
    password = (data.get('UserPwd') or data.get('Password') or '').strip()
    if not password:
        return jsonify(Success=False, Message='请输入当前账号密码'), 400
    if not verify_password(user.password, password):
        return jsonify(Success=False, Message='账号密码错误，未执行注销'), 403

    try:
        hard_delete_user_account(user)
        db.session.delete(user)
        db.session.commit()
        return jsonify(Success=True, Message='账号删除成功')
    except Exception as e:
        db.session.rollback()
        current_app.logger.exception('delete account failed for user_id=%s', g.jwt_user_id)
        return jsonify(Success=False, Message=f'删除账号失败: {str(e)}'), 500
