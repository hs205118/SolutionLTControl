import os
import json
from flask import Blueprint, jsonify, current_app
from extensions import db
from models.config import Language

languages_bp = Blueprint('languages', __name__)


@languages_bp.route('/getLanguages', methods=['GET'])
def get_languages():
    langs = Language.query.filter_by(is_deleted=False).all()
    data = []
    for l in langs:
        data.append({
            'Id': l.id, 'UId': l.uid, 'Code': l.code, 'Name': l.name,
            'Version': l.version, 'FileMD5': l.file_md5,
            'FileName': l.file_name, 'FilePath': l.file_path,
            'CreateDateTime': l.create_date_time.isoformat() if l.create_date_time else None,
        })
    return jsonify(success=True, data=data)


@languages_bp.route('/download/<uid>', methods=['GET'])
def download_language_pack(uid):
    lang = Language.query.filter_by(uid=uid, is_deleted=False).first()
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
