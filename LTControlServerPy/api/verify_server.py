from flask import Blueprint, jsonify

verify_bp = Blueprint('verify_server', __name__)


@verify_bp.route('/verify', methods=['GET'])
def verify():
    return jsonify(success=True, message='VerifyPass')
