import os
import json
from flask import Blueprint, jsonify, current_app
from models.config import SettingConfig
from utils import get_optional_jwt_user

setting_config_bp = Blueprint('setting_config', __name__)


def _is_admin_request():
    user = get_optional_jwt_user()
    return bool(user and user.is_admin)


def _setting_config_query():
    query = SettingConfig.query.filter(
        SettingConfig.is_deleted == False,
        SettingConfig.code != 'PrivacyPolicyVersion'
    )
    if not _is_admin_request():
        query = query.filter(SettingConfig.is_published == True)
    return query


@setting_config_bp.route('/version', methods=['GET'])
def get_version():
    cfg = SettingConfig.query.filter_by(code='PrivacyPolicyVersion', is_deleted=False).first()
    if cfg:
        return jsonify(Success=True, Version=cfg.version)
    return jsonify(Success=True, Version='1.0')


@setting_config_bp.route('/getConfigs', methods=['GET'])
def get_configs():
    # 2026-04-16: Exclude PrivacyPolicyVersion from config list to fix APP showing privacy policy in config downloads
    configs = _setting_config_query().all()
    data = []
    for c in configs:
        data.append({
            'Id': c.id, 'UId': c.uid, 'Code': c.code, 'Name': c.name,
            'Version': c.version, 'FileMD5': c.file_md5,
            'FileName': c.file_name, 'FilePath': c.file_path,
            'IsPublished': bool(c.is_published),
            'CreateDateTime': c.create_date_time.isoformat() if c.create_date_time else None,
        })
    return jsonify(success=True, data=data)


@setting_config_bp.route('/download/<uid>', methods=['GET'])
def download_config(uid):
    cfg = _setting_config_query().filter(SettingConfig.uid == uid).first()
    if not cfg or not cfg.file_path:
        return jsonify(success=False, message='Config not found'), 404

    upload_dir = current_app.config['UPLOAD_DIR']
    file_path = os.path.join(upload_dir, cfg.file_path)
    if not os.path.isfile(file_path):
        return jsonify(success=False, message='File not found on server'), 404

    with open(file_path, 'r', encoding='utf-8') as f:
        content = f.read()

    try:
        json_content = json.loads(content)
        return jsonify(json_content)
    except json.JSONDecodeError:
        return current_app.response_class(content, mimetype='application/json')
