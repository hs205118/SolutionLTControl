from flask import Blueprint, jsonify
from models.config import SettingConfig

privacy_bp = Blueprint('privacy', __name__)


@privacy_bp.route('/version', methods=['GET'])
def get_privacy_version():
    cfg = SettingConfig.query.filter_by(code='PrivacyPolicyVersion', is_deleted=False).first()
    if cfg:
        return jsonify(Success=True, Version=cfg.version)
    return jsonify(Success=True, Version='1.0')
