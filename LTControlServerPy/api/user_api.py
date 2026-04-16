from flask import Blueprint, jsonify, g
from utils import jwt_required

user_api_bp = Blueprint('user_api', __name__)


@user_api_bp.route('/profile', methods=['GET'])
@jwt_required
def profile():
    return jsonify(UserId=g.jwt_user_id, UserName=g.jwt_user_name)
