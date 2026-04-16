import os
import uuid
from datetime import datetime, timezone
from flask import Blueprint, request, jsonify, current_app
from extensions import db
from models.log import ErrorLog

error_log_bp = Blueprint('error_log', __name__)


@error_log_bp.route('/upload', methods=['POST'])
def upload_error_log():
    log_dir = current_app.config['ERROR_LOG_DIR']
    os.makedirs(log_dir, exist_ok=True)

    remark = request.form.get('remark', '')
    file_name = request.form.get('fileName', '')

    uploaded_file = request.files.get('file')
    if not uploaded_file:
        return jsonify(Success=False, Message='No file uploaded')

    if not file_name:
        file_name = uploaded_file.filename or 'unknown.log'

    # Save with timestamp prefix
    ts = datetime.now().strftime('%Y%m%d_%H%M%S')
    save_name = f"{ts}_{uuid.uuid4().hex[:8]}_{file_name}"
    save_path = os.path.join(log_dir, save_name)

    uploaded_file.save(save_path)
    file_size = os.path.getsize(save_path)

    log_entry = ErrorLog(
        file_name=file_name,
        file_path=save_name,
        file_size=file_size,
        remark=remark,
        upload_time=datetime.now(timezone.utc),
        is_processed=False,
    )
    db.session.add(log_entry)
    db.session.commit()

    return jsonify(Success=True, Message='Upload successful')
