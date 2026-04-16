import os
import io
import csv
import json
import uuid
import hashlib
from datetime import datetime, timezone
from flask import (
    Blueprint, render_template, request, redirect, url_for, flash,
    jsonify, send_file, current_app, session,
)
from flask_login import login_user, logout_user, login_required, current_user
from extensions import db
from models.user import User, Role, UserRole, Menu, RoleMenu
from models.config import Language, SettingConfig, SystemConfig
from models.log import ErrorLog
from models.data import (
    DataCollectionRecord, DataCollectionPacket,
    DataInspectionRecord, DataInspectionPoint, DataInspectionPacket,
)
from utils import md5_hash

admin_bp = Blueprint('admin', __name__, template_folder='../templates')

login_manager_cfg = None


@admin_bp.record_once
def on_register(state):
    state.app.config.setdefault('LOGIN_VIEW', 'admin.login')
    from extensions import login_manager
    login_manager.login_view = 'admin.login'


# ─── Auth ──────────────────────────────────────────────────────

@admin_bp.route('/login', methods=['GET', 'POST'])
def login():
    if request.method == 'GET':
        return render_template('login.html')

    login_name = request.form.get('login_name', '').strip()
    password = request.form.get('password', '').strip()
    if not login_name or not password:
        flash('请输入用户名和密码', 'danger')
        return render_template('login.html')

    # Support login by account or email
    user = User.query.filter_by(login_name=login_name, is_deleted=False).first()
    if not user and '@' in login_name:
        user = User.query.filter_by(email=login_name, is_deleted=False).first()
    if not user:
        flash('用户不存在', 'danger')
        return render_template('login.html')
    if user.status == 3:
        flash('用户已被禁用', 'danger')
        return render_template('login.html')
    if user.password != md5_hash(password):
        flash('密码错误', 'danger')
        return render_template('login.html')

    login_user(user)
    return redirect(url_for('admin.dashboard'))


@admin_bp.route('/logout')
@login_required
def logout():
    logout_user()
    return redirect(url_for('admin.login'))


@admin_bp.route('/forgot_password')
def forgot_password_page():
    return render_template('forgot_password.html')


@admin_bp.route('/api/admin/forgot_password/send_code', methods=['POST'])
def api_send_verification_code():
    from datetime import timedelta
    from models.log import VerificationCode
    from email_utils import generate_verification_code, send_verification_email

    data = request.get_json(silent=True) or {}
    email = data.get('email', '').strip()
    if not email:
        return jsonify(flag=False, msg='请输入邮箱地址')

    user = User.query.filter_by(email=email, is_deleted=False).first()
    if not user:
        return jsonify(flag=False, msg='该邮箱未注册')

    # Rate limit: 60 seconds
    recent = VerificationCode.query.filter_by(email=email, used=False).order_by(
        VerificationCode.created_at.desc()).first()
    if recent and not recent.is_expired:
        elapsed = (datetime.now(timezone.utc) - recent.created_at.replace(tzinfo=timezone.utc)).total_seconds()
        if elapsed < 60:
            return jsonify(flag=False, msg=f'请{int(60 - elapsed)}秒后再试')

    code = generate_verification_code()
    vc = VerificationCode(
        email=email,
        code=code,
        expires_at=datetime.now(timezone.utc) + timedelta(minutes=10),
    )
    db.session.add(vc)
    db.session.commit()

    try:
        send_verification_email(email, code)
    except Exception as e:
        return jsonify(flag=False, msg=f'发送邮件失败: {str(e)}')

    return jsonify(flag=True, msg='验证码已发送到您的邮箱')


@admin_bp.route('/api/admin/forgot_password/reset', methods=['POST'])
def api_reset_password():
    from models.log import VerificationCode

    data = request.get_json(silent=True) or {}
    email = data.get('email', '').strip()
    code = data.get('code', '').strip()
    new_pwd = data.get('new_password', '').strip()
    confirm_pwd = data.get('confirm_password', '').strip()

    if not all([email, code, new_pwd, confirm_pwd]):
        return jsonify(flag=False, msg='所有字段都必须填写')
    if new_pwd != confirm_pwd:
        return jsonify(flag=False, msg='两次输入密码不一致')
    if len(new_pwd) < 6:
        return jsonify(flag=False, msg='密码长度不能少于6位')

    vc = VerificationCode.query.filter_by(email=email, code=code, used=False).order_by(
        VerificationCode.created_at.desc()).first()
    if not vc:
        return jsonify(flag=False, msg='验证码无效')
    if vc.is_expired:
        return jsonify(flag=False, msg='验证码已过期，请重新获取')

    user = User.query.filter_by(email=email, is_deleted=False).first()
    if not user:
        return jsonify(flag=False, msg='用户不存在')

    user.password = md5_hash(new_pwd)
    user.update_date_time = datetime.now(timezone.utc)
    vc.used = True
    db.session.commit()

    return jsonify(flag=True, msg='密码重置成功，请使用新密码登录')


@admin_bp.route('/admin')
@login_required
def dashboard():
    return render_template('dashboard.html')


# ─── User Management ──────────────────────────────────────────

@admin_bp.route('/users')
@login_required
def user_list():
    return render_template('users.html')


@admin_bp.route('/api/admin/users', methods=['GET'])
@login_required
def api_user_list():
    page = request.args.get('page', 1, type=int)
    per_page = request.args.get('per_page', 20, type=int)
    keyword = request.args.get('keyword', '').strip()

    query = User.query.filter_by(is_deleted=False)
    if keyword:
        query = query.filter(
            db.or_(User.login_name.contains(keyword), User.real_name.contains(keyword))
        )
    pagination = query.order_by(User.id.desc()).paginate(page=page, per_page=per_page, error_out=False)
    items = []
    for u in pagination.items:
        items.append({
            'id': u.id, 'login_name': u.login_name, 'real_name': u.real_name,
            'email': u.email, 'status': u.status, 'status_name': u.status_name,
            'is_admin': u.is_admin,
            'create_date_time': u.create_date_time.strftime('%Y-%m-%d %H:%M') if u.create_date_time else '',
        })
    return jsonify(flag=True, data=items, total=pagination.total, pages=pagination.pages)


@admin_bp.route('/api/admin/users', methods=['POST'])
@login_required
def api_user_add():
    data = request.get_json(silent=True) or {}
    login_name = data.get('login_name', '').strip()
    real_name = data.get('real_name', '').strip()
    email = data.get('email', '').strip()
    password = data.get('password', '').strip()
    status = data.get('status', 2)

    if not all([login_name, real_name, email, password]):
        return jsonify(flag=False, msg='所有字段都必须填写')

    if User.query.filter_by(login_name=login_name).first():
        return jsonify(flag=False, msg='用户名已存在')

    user = User(login_name=login_name, real_name=real_name, email=email,
                password=md5_hash(password), status=status)
    db.session.add(user)
    db.session.flush()

    role_id = data.get('role_id', 2)
    db.session.add(UserRole(user_id=user.id, role_id=role_id))
    db.session.commit()
    return jsonify(flag=True, msg='添加成功')


@admin_bp.route('/api/admin/users/<int:user_id>', methods=['PUT'])
@login_required
def api_user_edit(user_id):
    user = User.query.get_or_404(user_id)
    data = request.get_json(silent=True) or {}

    user.real_name = data.get('real_name', user.real_name)
    user.email = data.get('email', user.email)
    user.status = data.get('status', user.status)
    user.mark = data.get('mark', user.mark)
    user.update_date_time = datetime.now(timezone.utc)

    new_pwd = data.get('password', '').strip()
    if new_pwd:
        user.password = md5_hash(new_pwd)

    db.session.commit()
    return jsonify(flag=True, msg='修改成功')


@admin_bp.route('/api/admin/users/<int:user_id>/disable', methods=['POST'])
@login_required
def api_user_disable(user_id):
    if user_id == current_user.id:
        return jsonify(flag=False, msg='不能禁用自己')
    user = User.query.get_or_404(user_id)
    user.status = 3
    user.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='已禁用')


@admin_bp.route('/api/admin/users/<int:user_id>/enable', methods=['POST'])
@login_required
def api_user_enable(user_id):
    user = User.query.get_or_404(user_id)
    user.status = 2
    user.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='已启用')


@admin_bp.route('/api/admin/users/all', methods=['GET'])
@login_required
def api_all_users():
    if current_user.is_admin:
        users = User.query.filter_by(is_deleted=False, status=2).all()
    else:
        users = [current_user]
    return jsonify(flag=True, data=[{'login_name': u.login_name, 'real_name': u.real_name} for u in users])


# ─── Password Management ──────────────────────────────────────

@admin_bp.route('/change_password')
@login_required
def change_password_page():
    return render_template('change_password.html')


@admin_bp.route('/api/admin/change_password', methods=['POST'])
@login_required
def api_change_password():
    data = request.get_json(silent=True) or {}
    orig = data.get('orig_password', '').strip()
    new_pwd = data.get('new_password', '').strip()
    confirm = data.get('confirm_password', '').strip()

    if not all([orig, new_pwd, confirm]):
        return jsonify(flag=False, msg='所有字段都必须填写')
    if new_pwd != confirm:
        return jsonify(flag=False, msg='两次输入密码不一致')
    if current_user.password != md5_hash(orig):
        return jsonify(flag=False, msg='原密码错误')
    if md5_hash(new_pwd) == current_user.password:
        return jsonify(flag=False, msg='新密码不能与原密码相同')

    current_user.password = md5_hash(new_pwd)
    current_user.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='密码修改成功')


# ─── Privacy Upgrade ──────────────────────────────────────────

@admin_bp.route('/privacy_config')
@login_required
def privacy_config_page():
    cfg = SettingConfig.query.filter_by(code='PrivacyPolicyVersion', is_deleted=False).first()
    version = cfg.version if cfg else '1.0'
    update_time = cfg.update_date_time if cfg else None
    return render_template('privacy_config.html', version=version, update_time=update_time)


@admin_bp.route('/api/admin/privacy/upgrade', methods=['POST'])
@login_required
def api_privacy_upgrade():
    cfg = SettingConfig.query.filter_by(code='PrivacyPolicyVersion', is_deleted=False).first()
    if not cfg:
        cfg = SettingConfig(code='PrivacyPolicyVersion', name='隐私政策版本', version='1.0.1')
        db.session.add(cfg)
    else:
        cfg.version = _increment_version(cfg.version)
        cfg.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg=f'隐私升级成功，当前版本: {cfg.version}', version=cfg.version)


def _increment_version(v):
    parts = v.split('.')
    try:
        parts[-1] = str(int(parts[-1]) + 1)
    except ValueError:
        parts.append('1')
    return '.'.join(parts)


# ─── Language Management ──────────────────────────────────────

@admin_bp.route('/languages')
@login_required
def language_list():
    return render_template('languages.html')


@admin_bp.route('/api/admin/languages', methods=['GET'])
@login_required
def api_language_list():
    page = request.args.get('page', 1, type=int)
    per_page = request.args.get('per_page', 20, type=int)
    keyword = request.args.get('keyword', '').strip()

    query = Language.query.filter_by(is_deleted=False)
    if keyword:
        query = query.filter(db.or_(
            Language.name.contains(keyword), Language.code.contains(keyword),
            Language.file_name.contains(keyword),
        ))
    pagination = query.order_by(Language.id.desc()).paginate(page=page, per_page=per_page, error_out=False)
    items = [{
        'id': l.id, 'uid': l.uid, 'code': l.code, 'name': l.name,
        'version': l.version, 'file_name': l.file_name,
        'create_date_time': l.create_date_time.strftime('%Y-%m-%d %H:%M') if l.create_date_time else '',
    } for l in pagination.items]
    return jsonify(flag=True, data=items, total=pagination.total, pages=pagination.pages)


@admin_bp.route('/api/admin/languages/upload', methods=['POST'])
@login_required
def api_language_upload():
    return _handle_config_upload(Language, 'Language')


@admin_bp.route('/api/admin/languages/download/<uid>')
@login_required
def admin_language_download(uid):
    lang = Language.query.filter_by(uid=uid, is_deleted=False).first()
    if not lang:
        flash('文件不存在', 'danger')
        return redirect(url_for('admin.language_list'))
    return _download_config_file(lang)


# ─── Setting Config Management ────────────────────────────────

@admin_bp.route('/configs')
@login_required
def config_list():
    return render_template('configs.html')


@admin_bp.route('/api/admin/configs', methods=['GET'])
@login_required
def api_config_list():
    page = request.args.get('page', 1, type=int)
    per_page = request.args.get('per_page', 20, type=int)
    keyword = request.args.get('keyword', '').strip()

    query = SettingConfig.query.filter_by(is_deleted=False)
    # Exclude the PrivacyPolicyVersion record from config file listing
    query = query.filter(SettingConfig.file_name.isnot(None))
    if keyword:
        query = query.filter(db.or_(
            SettingConfig.name.contains(keyword), SettingConfig.code.contains(keyword),
        ))
    pagination = query.order_by(SettingConfig.id.desc()).paginate(page=page, per_page=per_page, error_out=False)
    items = [{
        'id': c.id, 'uid': c.uid, 'code': c.code, 'name': c.name,
        'version': c.version, 'file_name': c.file_name,
        'create_date_time': c.create_date_time.strftime('%Y-%m-%d %H:%M') if c.create_date_time else '',
    } for c in pagination.items]
    return jsonify(flag=True, data=items, total=pagination.total, pages=pagination.pages)


@admin_bp.route('/api/admin/configs/upload', methods=['POST'])
@login_required
def api_config_upload():
    return _handle_config_upload(SettingConfig, 'LTConfig')


@admin_bp.route('/api/admin/configs/download/<uid>')
@login_required
def admin_config_download(uid):
    cfg = SettingConfig.query.filter_by(uid=uid, is_deleted=False).first()
    if not cfg:
        flash('文件不存在', 'danger')
        return redirect(url_for('admin.config_list'))
    return _download_config_file(cfg)


# ─── Error Log Management ─────────────────────────────────────

@admin_bp.route('/error_logs')
@login_required
def error_log_list():
    return render_template('error_logs.html')


@admin_bp.route('/api/admin/error_logs', methods=['GET'])
@login_required
def api_error_log_list():
    page = request.args.get('page', 1, type=int)
    per_page = request.args.get('per_page', 20, type=int)
    keyword = request.args.get('keyword', '').strip()
    status_filter = request.args.get('status', '').strip()

    query = ErrorLog.query.filter_by(is_deleted=False)
    if keyword:
        query = query.filter(db.or_(
            ErrorLog.file_name.contains(keyword), ErrorLog.remark.contains(keyword),
        ))
    if status_filter == 'processed':
        query = query.filter_by(is_processed=True)
    elif status_filter == 'unprocessed':
        query = query.filter_by(is_processed=False)

    pagination = query.order_by(ErrorLog.upload_time.desc()).paginate(page=page, per_page=per_page, error_out=False)
    items = [{
        'id': e.id, 'file_name': e.file_name, 'file_size': e.file_size,
        'remark': e.remark,
        'upload_time': e.upload_time.strftime('%Y-%m-%d %H:%M') if e.upload_time else '',
        'is_processed': e.is_processed,
        'processed_time': e.processed_time.strftime('%Y-%m-%d %H:%M') if e.processed_time else '',
        'processed_remark': e.processed_remark or '',
    } for e in pagination.items]
    return jsonify(flag=True, data=items, total=pagination.total, pages=pagination.pages)


@admin_bp.route('/api/admin/error_logs/<int:log_id>/download')
@login_required
def api_error_log_download(log_id):
    log = ErrorLog.query.get_or_404(log_id)
    log_dir = current_app.config['ERROR_LOG_DIR']
    file_path = os.path.join(log_dir, log.file_path)
    if not os.path.isfile(file_path):
        return jsonify(flag=False, msg='文件不存在'), 404
    return send_file(file_path, as_attachment=True, download_name=log.file_name)


@admin_bp.route('/api/admin/error_logs/<int:log_id>/process', methods=['POST'])
@login_required
def api_error_log_process(log_id):
    log = ErrorLog.query.get_or_404(log_id)
    data = request.get_json(silent=True) or {}
    log.is_processed = True
    log.processed_time = datetime.now(timezone.utc)
    log.processed_remark = data.get('remark', '')
    db.session.commit()
    return jsonify(flag=True, msg='已标记为已处理')


@admin_bp.route('/api/admin/error_logs/<int:log_id>/unprocess', methods=['POST'])
@login_required
def api_error_log_unprocess(log_id):
    log = ErrorLog.query.get_or_404(log_id)
    log.is_processed = False
    log.processed_time = None
    log.processed_remark = None
    db.session.commit()
    return jsonify(flag=True, msg='已标记为未处理')


# ─── User Data - Collection Records ──────────────────────────

@admin_bp.route('/collection_records')
@login_required
def collection_records_page():
    return render_template('collection_records.html')


@admin_bp.route('/api/admin/collection_records', methods=['GET'])
@login_required
def api_collection_records():
    page = request.args.get('page', 1, type=int)
    per_page = request.args.get('per_page', 20, type=int)
    keyword = request.args.get('keyword', '').strip()
    start_time = request.args.get('start_time', '').strip()
    end_time = request.args.get('end_time', '').strip()
    user_code = request.args.get('user_code', '').strip()

    if not current_user.is_admin:
        user_code = current_user.login_name

    query = DataCollectionRecord.query.filter_by(is_deleted=False)
    if user_code:
        query = query.filter_by(user_code=user_code)
    if keyword:
        query = query.filter(db.or_(
            DataCollectionRecord.show_name.contains(keyword),
            DataCollectionRecord.mt_name.contains(keyword),
        ))
    if start_time:
        query = query.filter(DataCollectionRecord.create_date_time >= start_time)
    if end_time:
        query = query.filter(DataCollectionRecord.create_date_time <= end_time + ' 23:59:59')

    pagination = query.order_by(DataCollectionRecord.create_date_time.desc()).paginate(
        page=page, per_page=per_page, error_out=False)

    items = []
    for r in pagination.items:
        packets = DataCollectionPacket.query.filter_by(
            data_collection_record_uid=r.uid, is_deleted=False
        ).all()
        items.append({
            'id': r.id, 'uid': r.uid, 'user_code': r.user_code,
            'show_name': r.show_name, 'mt_name': r.mt_name, 'mt_code': r.mt_code,
            'create_date_time': r.create_date_time.strftime('%Y-%m-%d %H:%M:%S') if r.create_date_time else '',
            'packets': [{
                'id': p.id, 'value': p.value, 'decimal_places': p.decimal_places,
                'unite_name': p.unite_name, 'unite_code': p.unite_code,
                'create_date_time': p.create_date_time.strftime('%Y-%m-%d %H:%M:%S') if p.create_date_time else '',
            } for p in packets],
        })
    return jsonify(flag=True, data=items, total=pagination.total, pages=pagination.pages)


@admin_bp.route('/api/admin/collection_records/export', methods=['GET'])
@login_required
def api_collection_export():
    keyword = request.args.get('keyword', '').strip()
    start_time = request.args.get('start_time', '').strip()
    end_time = request.args.get('end_time', '').strip()
    user_code = request.args.get('user_code', '').strip()

    if not current_user.is_admin:
        user_code = current_user.login_name

    query = DataCollectionRecord.query.filter_by(is_deleted=False)
    if user_code:
        query = query.filter_by(user_code=user_code)
    if keyword:
        query = query.filter(db.or_(
            DataCollectionRecord.show_name.contains(keyword),
            DataCollectionRecord.mt_name.contains(keyword),
        ))
    if start_time:
        query = query.filter(DataCollectionRecord.create_date_time >= start_time)
    if end_time:
        query = query.filter(DataCollectionRecord.create_date_time <= end_time + ' 23:59:59')

    records = query.order_by(DataCollectionRecord.create_date_time.desc()).all()

    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(['序号', '设备名称', '采集时间', '值', '材料名称', '单位'])

    idx = 1
    for r in records:
        packets = DataCollectionPacket.query.filter_by(
            data_collection_record_uid=r.uid, is_deleted=False).all()
        for p in packets:
            writer.writerow([
                idx, r.show_name,
                r.create_date_time.strftime('%Y-%m-%d %H:%M:%S') if r.create_date_time else '',
                p.value, r.mt_name, p.unite_name,
            ])
            idx += 1

    output.seek(0)
    buf = io.BytesIO(output.getvalue().encode('utf-8-sig'))
    ts = datetime.now().strftime('%Y%m%d_%H%M%S')
    return send_file(buf, mimetype='text/csv', as_attachment=True,
                     download_name=f'采集记录_{ts}.csv')


# ─── User Data - Inspection Records ──────────────────────────

@admin_bp.route('/inspection_records')
@login_required
def inspection_records_page():
    return render_template('inspection_records.html')


@admin_bp.route('/api/admin/inspection_records', methods=['GET'])
@login_required
def api_inspection_records():
    page = request.args.get('page', 1, type=int)
    per_page = request.args.get('per_page', 20, type=int)
    keyword = request.args.get('keyword', '').strip()
    start_time = request.args.get('start_time', '').strip()
    end_time = request.args.get('end_time', '').strip()
    user_code = request.args.get('user_code', '').strip()

    if not current_user.is_admin:
        user_code = current_user.login_name

    query = DataInspectionRecord.query.filter_by(is_deleted=False)
    if user_code:
        query = query.filter_by(user_code=user_code)
    if keyword:
        query = query.filter(db.or_(
            DataInspectionRecord.inspection_name.contains(keyword),
            DataInspectionRecord.inspection_person.contains(keyword),
        ))
    if start_time:
        query = query.filter(DataInspectionRecord.create_date_time >= start_time)
    if end_time:
        query = query.filter(DataInspectionRecord.create_date_time <= end_time + ' 23:59:59')

    pagination = query.order_by(DataInspectionRecord.create_date_time.desc()).paginate(
        page=page, per_page=per_page, error_out=False)

    items = []
    for r in pagination.items:
        points = DataInspectionPoint.query.filter_by(
            data_inspection_record_uid=r.uid, is_deleted=False
        ).all()
        points_data = []
        for pt in points:
            packets = DataInspectionPacket.query.filter_by(
                data_inspection_point_uid=pt.uid, is_deleted=False
            ).all()
            points_data.append({
                'id': pt.id, 'uid': pt.uid, 'point_name': pt.point_name,
                'point_mark': pt.point_mark, 'point_order': pt.point_order,
                'show_name': pt.show_name, 'mt_name': pt.mt_name,
                'unite_name': pt.unite_name,
                'packets': [{
                    'id': pk.id, 'value': pk.value, 'decimal_places': pk.decimal_places,
                    'create_date_time': pk.create_date_time.strftime('%Y-%m-%d %H:%M:%S') if pk.create_date_time else '',
                } for pk in packets],
            })
        items.append({
            'id': r.id, 'uid': r.uid, 'user_code': r.user_code,
            'inspection_name': r.inspection_name,
            'inspection_time': r.inspection_time.strftime('%Y-%m-%d %H:%M:%S') if r.inspection_time else '',
            'inspection_person': r.inspection_person, 'location': r.location,
            'inspection_mark': r.inspection_mark,
            'create_date_time': r.create_date_time.strftime('%Y-%m-%d %H:%M:%S') if r.create_date_time else '',
            'point_count': len(points),
            'points': points_data,
        })
    return jsonify(flag=True, data=items, total=pagination.total, pages=pagination.pages)


@admin_bp.route('/api/admin/inspection_records/export', methods=['GET'])
@login_required
def api_inspection_export():
    keyword = request.args.get('keyword', '').strip()
    start_time = request.args.get('start_time', '').strip()
    end_time = request.args.get('end_time', '').strip()
    user_code = request.args.get('user_code', '').strip()

    if not current_user.is_admin:
        user_code = current_user.login_name

    query = DataInspectionRecord.query.filter_by(is_deleted=False)
    if user_code:
        query = query.filter_by(user_code=user_code)
    if keyword:
        query = query.filter(db.or_(
            DataInspectionRecord.inspection_name.contains(keyword),
            DataInspectionRecord.inspection_person.contains(keyword),
        ))
    if start_time:
        query = query.filter(DataInspectionRecord.create_date_time >= start_time)
    if end_time:
        query = query.filter(DataInspectionRecord.create_date_time <= end_time + ' 23:59:59')

    records = query.order_by(DataInspectionRecord.create_date_time.desc()).all()

    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(['巡检名称', '巡检时间', '巡检人', '地点', '备注', '测点', '设备', '测点备注', '单位', '值', '测量项', '测量时间'])

    for r in records:
        points = DataInspectionPoint.query.filter_by(
            data_inspection_record_uid=r.uid, is_deleted=False).all()
        for pt in points:
            packets = DataInspectionPacket.query.filter_by(
                data_inspection_point_uid=pt.uid, is_deleted=False).all()
            for pk in packets:
                writer.writerow([
                    r.inspection_name,
                    r.inspection_time.strftime('%Y-%m-%d %H:%M:%S') if r.inspection_time else '',
                    r.inspection_person, r.location, r.inspection_mark,
                    pt.point_name, pt.show_name, pt.point_mark,
                    pt.unite_name, pk.value, pt.mt_name,
                    pk.create_date_time.strftime('%Y-%m-%d %H:%M:%S') if pk.create_date_time else '',
                ])

    output.seek(0)
    buf = io.BytesIO(output.getvalue().encode('utf-8-sig'))
    ts = datetime.now().strftime('%Y%m%d_%H%M%S')
    return send_file(buf, mimetype='text/csv', as_attachment=True,
                     download_name=f'巡检记录_{ts}.csv')


# ─── System Settings ─────────────────────────────────────────

@admin_bp.route('/system_settings')
@login_required
def system_settings_page():
    if not current_user.is_admin:
        flash('权限不足', 'danger')
        return redirect(url_for('admin.dashboard'))
    return render_template('system_settings.html')


@admin_bp.route('/api/admin/system_settings/smtp', methods=['GET'])
@login_required
def api_get_smtp_settings():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足')
    rows = SystemConfig.query.filter_by(category='email_settings').all()
    settings = {r.key: r.value for r in rows}
    # Mask password
    if settings.get('smtp_password'):
        settings['smtp_password'] = '******'
    return jsonify(flag=True, data=settings)


@admin_bp.route('/api/admin/system_settings/smtp', methods=['POST'])
@login_required
def api_save_smtp_settings():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足')
    data = request.get_json(silent=True) or {}

    fields = {
        'smtp_host': ('SMTP服务器', '如 smtp.qq.com'),
        'smtp_port': ('SMTP端口', '465(SSL) 或 587(STARTTLS)'),
        'smtp_user': ('SMTP账号', '发件人邮箱地址'),
        'smtp_password': ('SMTP密码/授权码', '邮箱授权码'),
        'sender_name': ('发件人名称', '显示在收件人邮箱中的名称'),
        'use_ssl': ('使用SSL', 'true 或 false'),
        'enabled': ('启用邮件服务', 'true 或 false'),
    }

    for key, (desc, hint) in fields.items():
        val = data.get(key, '')
        if key == 'smtp_password' and val == '******':
            continue  # Don't update if masked
        existing = SystemConfig.query.filter_by(category='email_settings', key=key).first()
        if existing:
            existing.value = str(val)
        else:
            db.session.add(SystemConfig(
                category='email_settings', key=key,
                value=str(val), description=desc,
            ))
    db.session.commit()
    return jsonify(flag=True, msg='SMTP配置已保存')


@admin_bp.route('/api/admin/system_settings/smtp/test', methods=['POST'])
@login_required
def api_test_smtp():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足')
    data = request.get_json(silent=True) or {}
    to_email = data.get('to_email', '').strip()
    if not to_email:
        return jsonify(flag=False, msg='请输入测试邮箱地址')
    try:
        from email_utils import send_test_email
        send_test_email(to_email)
        return jsonify(flag=True, msg=f'测试邮件已发送至 {to_email}')
    except Exception as e:
        return jsonify(flag=False, msg=f'发送失败: {str(e)}')


# ─── Helper Functions ─────────────────────────────────────────

def _handle_config_upload(model_cls, verify_tag):
    upload_dir = current_app.config['UPLOAD_DIR']
    os.makedirs(upload_dir, exist_ok=True)

    files = request.files.getlist('files')
    if not files:
        return jsonify(flag=False, msg='请选择文件')

    results = []
    for f in files:
        try:
            content = f.read()
            data = json.loads(content.decode('utf-8'))

            # Validate
            tag = data.get('VerifyTag', '')
            if tag != verify_tag:
                results.append({'file': f.filename, 'success': False, 'msg': f'VerifyTag必须为"{verify_tag}"'})
                continue

            code = data.get('Code', '')
            name = data.get('Name', '')
            version = data.get('Version', '')
            if not all([code, name, version]):
                results.append({'file': f.filename, 'success': False, 'msg': '缺少Code/Name/Version字段'})
                continue

            # Save file
            save_name = f"{uuid.uuid4().hex}.json"
            save_path = os.path.join(upload_dir, save_name)
            with open(save_path, 'wb') as fp:
                fp.write(content)

            file_md5 = hashlib.md5(content).hexdigest()

            # Upsert
            existing = model_cls.query.filter_by(code=code, is_deleted=False).first()
            if existing:
                if version <= existing.version:
                    results.append({'file': f.filename, 'success': False, 'msg': f'版本号必须大于当前版本({existing.version})'})
                    os.remove(save_path)
                    continue
                existing.name = name
                existing.version = version
                existing.file_md5 = file_md5
                existing.file_name = f.filename
                existing.file_path = save_name
                existing.update_date_time = datetime.now(timezone.utc)
            else:
                obj = model_cls(code=code, name=name, version=version,
                                file_md5=file_md5, file_name=f.filename, file_path=save_name)
                db.session.add(obj)

            db.session.commit()
            results.append({'file': f.filename, 'success': True, 'msg': '上传成功'})
        except json.JSONDecodeError:
            results.append({'file': f.filename, 'success': False, 'msg': '文件不是有效的JSON格式'})
        except Exception as e:
            results.append({'file': f.filename, 'success': False, 'msg': str(e)})

    all_ok = all(r['success'] for r in results)
    return jsonify(flag=all_ok, msg='上传完成', results=results)


def _download_config_file(obj):
    upload_dir = current_app.config['UPLOAD_DIR']
    file_path = os.path.join(upload_dir, obj.file_path)
    if not os.path.isfile(file_path):
        return jsonify(flag=False, msg='文件不存在'), 404
    return send_file(file_path, as_attachment=True, download_name=obj.file_name)
