import os
import json
from flask import Blueprint, jsonify, current_app
from models.config import Language
from utils import get_optional_jwt_user

languages_bp = Blueprint('languages', __name__)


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
