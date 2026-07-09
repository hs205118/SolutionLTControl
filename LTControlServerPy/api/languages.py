import os
import json
from flask import Blueprint, jsonify, current_app
from models.config import Language
from utils import get_optional_jwt_user

languages_bp = Blueprint('languages', __name__)

# 修改时间：2026-07-09  修改原因：getLanguages 在客户端每次启动及定期轮询时调用，
# 语言包列表属于低频变更的只读数据，对非管理员请求使用 Redis 缓存 300s，
# 大幅降低该接口对数据库的查询压力，减少手机端请求超时。
_LANGUAGES_CACHE_KEY = 'ltcontrol:catalog:languages:published'


def _is_admin_request():
    user = get_optional_jwt_user()
    return bool(user and user.is_admin)


def _language_query():
    query = Language.query.filter_by(is_deleted=False)
    if not _is_admin_request():
        query = query.filter(Language.is_published == True)
    return query


@languages_bp.route('/getLanguages', methods=['GET'])
def get_languages():
    is_admin = _is_admin_request()
    if not is_admin:
        try:
            from dashboard.live_cache import get_redis_only_cache
            cached = get_redis_only_cache(_LANGUAGES_CACHE_KEY)
            if cached is not None:
                return jsonify(success=True, data=cached)
        except Exception:
            pass
    langs = _language_query().all()
    data = []
    for l in langs:
        data.append({
            'Id': l.id, 'UId': l.uid, 'Code': l.code, 'Name': l.name,
            'Version': l.version, 'FileMD5': l.file_md5,
            'FileName': l.file_name, 'FilePath': l.file_path,
            'IsPublished': bool(l.is_published),
            'CreateDateTime': l.create_date_time.isoformat() if l.create_date_time else None,
        })
    if not is_admin:
        try:
            from dashboard.live_cache import set_redis_only_cache
            set_redis_only_cache(_LANGUAGES_CACHE_KEY, data, 300)
        except Exception:
            pass
    return jsonify(success=True, data=data)


@languages_bp.route('/download/<uid>', methods=['GET'])
def download_language_pack(uid):
    lang = _language_query().filter(Language.uid == uid).first()
    if not lang or not lang.file_path:
        return jsonify(success=False, message='Language pack not found'), 404

    upload_dir = current_app.config['UPLOAD_DIR']
    file_path = os.path.join(upload_dir, lang.file_path)
    if not os.path.isfile(file_path):
        return jsonify(success=False, message='File not found on server'), 404

    with open(file_path, 'r', encoding='utf-8') as f:
        content = f.read()

    try:
        json_content = json.loads(content)
        return jsonify(json_content)
    except json.JSONDecodeError:
        return current_app.response_class(content, mimetype='application/json')
