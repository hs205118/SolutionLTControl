from flask import Blueprint, g, jsonify, request

from extensions import db
from profile_config import get_user_profile_config, upsert_user_profile_config
from utils import jwt_required


user_profile_config_bp = Blueprint('user_profile_config', __name__)


@user_profile_config_bp.route('', methods=['GET'])
@jwt_required
def get_profile_config():
    # 修改时间：2026-07-06  修改原因：用户每次进入手机端个人中心时需要无感获取账号最新配置，同步到当前设备。
    return jsonify(Success=True, ProfileConfig=get_user_profile_config(g.jwt_user_id))


@user_profile_config_bp.route('', methods=['POST', 'PUT'])
@jwt_required
def save_profile_config():
    # 修改时间：2026-07-06  修改原因：个人中心配置在任一设备修改后需要保存到账号级配置，其他设备下次进入/登录时即可同步。
    data = request.get_json(silent=True) or {}
    payload = data.get('Config') if isinstance(data, dict) and 'Config' in data else data
    saved = upsert_user_profile_config(g.jwt_user_id, payload)
    if saved is None:
        return jsonify(Success=False, Message='Invalid profile config'), 400
    db.session.commit()
    return jsonify(Success=True, ProfileConfig=saved)
