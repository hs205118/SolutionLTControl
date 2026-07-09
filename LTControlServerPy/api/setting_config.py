import os
import json
from flask import Blueprint, jsonify, current_app
from models.config import SettingConfig
from utils import get_optional_jwt_user

setting_config_bp = Blueprint('setting_config', __name__)

# 修改时间：2026-07-09  修改原因：getConfigs 与 getLanguages 同类，客户端启动及轮询时频繁请求，
# 配置列表几乎只有管理员发布时才变动。对非管理员请求使用 Redis 缓存 300s，
# 降低数据库负载，减少手机端超时概率。
_CONFIGS_CACHE_KEY = 'ltcontrol:catalog:configs:published'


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
    is_admin = _is_admin_request()
    if not is_admin:
        try:
            from dashboard.live_cache import get_redis_only_cache
            cached = get_redis_only_cache(_CONFIGS_CACHE_KEY)
            if cached is not None:
                return jsonify(success=True, data=cached)
        except Exception:
            pass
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
    if not is_admin:
        try:
            from dashboard.live_cache import set_redis_only_cache
            set_redis_only_cache(_CONFIGS_CACHE_KEY, data, 300)
        except Exception:
            pass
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
