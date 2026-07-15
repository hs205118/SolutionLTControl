import os
import io
import csv
import json
import uuid
import hashlib
import hmac
import secrets
import re
import threading
import time
from decimal import Decimal
from datetime import datetime, timedelta, timezone
from sqlalchemy import and_
from flask import (
    Blueprint, render_template, request, redirect, url_for, flash,
    jsonify, send_file, current_app, session,
)
from flask_login import login_user, logout_user, login_required, current_user
from account_lifecycle import hard_delete_user_account, move_user_scoped_string_data
from extensions import db
from models.user import User, Role, UserRole, Menu, RoleMenu
from models.config import Language, SettingConfig, SystemConfig, UserProfileConfig
from models.log import ErrorLog
from models.data import (
    DataCollectionRecord, DataCollectionPacket,
    RawDataCollectionRecord, RawDataCollectionPacket,
    DataInspectionRecord, DataInspectionPoint, DataInspectionPacket,
)
from models.device import Device, DeviceBinding, DeviceStreamMeta
from models.measurement import MeasurementReport, MonitorMeasurementSession
# 修改时间：2026-05-30  修改原因：导入会员系统模型，供管理员管理会员套餐、激活卡、记录等
from models.membership import (
    PaymentAccount, MembershipPlan, ActivationCardCategory,
    ActivationCard, ActivationCardUsage, MembershipRecord, UserMembership,
)
from billing.crypto import decrypt_sensitive_text, encrypt_sensitive_text
from dashboard.live_cache import get_live_session, latest_live_packet, serialize_live_session
from dashboard.realtime import get_admin_revision, get_user_revision, wait_for_admin_update
from membership.service import (
    FREE_ACTIVATION_DAYS,
    can_apply_free_activation,
    extend_device_membership,
    get_device_membership,
    is_activation_code_enabled,
    membership_status_payload,
    paginate_activation_records,
    resolve_device_for_user,
    revoke_stale_auto_bind_grants,
    serialize_activation_record,
    activation_card_usage_count,
    consume_activation_card_for_device,
)
from monitor_board_cleanup import unbind_monitor_device_binding
from profile_config import get_user_profile_config, upsert_admin_managed_profile_config
from utils import hash_password, needs_password_upgrade, verify_password
from security_rate_limit import login_attempts, verification_attempts
from i18n import ui_message


_DURATION_FACTORS = {
    'day': 1,
    'month': 30,
    'year': 365,
}

_UPLOAD_LIMIT_FIELDS = {
    'localSerialSyncConfigLimit': ('本地串口同步配置数量上限', 10000),
    'dataLimitLocalCollection': ('本地采集单配置数据记录上限', 10000000),
    'dataLimitRemoteCollection': ('远程采集单配置数据记录上限', 10000000),
    'dataLimitInspection': ('巡检采集单配置数据记录上限', 10000000),
}

_GLOBAL_CAPACITY_LIMIT_CONFIG = {
    'localSerialSyncConfigLimit': ('device_sync', 'local_serial_config_limit', '本地串口同步配置数量上限', 10000),
    'dataLimitLocalCollection': ('data_quota', 'local_collection_max_records', '本地采集单配置数据记录上限', 10000000),
    'dataLimitRemoteCollection': ('data_quota', 'remote_collection_max_records', '远程采集单配置数据记录上限', 10000000),
    'dataLimitInspection': ('data_quota', 'inspection_max_records', '巡检采集单配置数据记录上限', 10000000),
}

_DURATION_CODES = {
    'day': 'D',
    'month': 'M',
    'year': 'Y',
}


def _normalize_duration_unit(unit: str) -> str:
    unit = (unit or '').strip().lower()
    if unit in ('day', 'month', 'year'):
        return unit
    return 'day'


def _duration_to_days(value: int, unit: str) -> int:
    return int(value) * _DURATION_FACTORS[_normalize_duration_unit(unit)]


def _duration_label_en(value: int, unit: str) -> str:
    u = _normalize_duration_unit(unit)
    if u == 'year':
        return f'{value} year(s)'
    if u == 'month':
        return f'{value} month(s)'
    return f'{value} day(s)'


def _card_name_token(name: str) -> str:
    # Keep only A-Z/0-9 for card-code readability and interoperability.
    token = re.sub(r'[^A-Z0-9]+', '', (name or '').upper())
    return token[:16] or 'PLAN'


def _card_signing_secret() -> str:
    return (
        current_app.config.get('CARD_SIGNING_SECRET')
        or current_app.config.get('RELAY_SHARED_SECRET')
        or current_app.config.get('SECRET_KEY')
        or 'meter-helper-card-sign'
    )


def _build_signed_card_code(category: ActivationCardCategory, activation_limit: int = 1) -> str:
    random_token = secrets.token_hex(5).upper()
    unit = _normalize_duration_unit(category.duration_unit)
    unit_code = _DURATION_CODES[unit]
    value = int(category.duration_value or 0)
    limit = max(1, int(activation_limit or 1))
    return f'LTMC-{limit}-{unit_code}-{value}-{random_token}'


def _decrypt_card_code(card: ActivationCard) -> str:
    seed = current_app.config.get('PAYMENT_FIELD_ENCRYPTION_KEY') or current_app.config.get('SECRET_KEY') or ''
    try:
        return decrypt_sensitive_text(card.plaintext_code_encrypted or '', seed)
    except Exception:
        current_app.logger.warning('Failed to decrypt activation card code id=%s', card.id, exc_info=True)
        return ''


def _serialize_card_row(card: ActivationCard) -> dict:
    used_count = activation_card_usage_count(card.id)
    limit = card.activation_limit_effective
    remaining = max(0, limit - used_count)
    if card.is_disabled:
        status = 'disabled'
        status_label = '已禁用'
    elif used_count <= 0:
        status = 'unused'
        status_label = '未使用'
    elif remaining <= 0:
        status = 'used_up'
        status_label = '已用完'
    else:
        status = 'partial'
        status_label = '部分使用'

    latest_usage = ActivationCardUsage.query.filter_by(
        card_id=card.id,
        is_deleted=False,
    ).order_by(ActivationCardUsage.id.desc()).first()
    usage = None
    if latest_usage:
        usage = {
            'user': latest_usage.user.login_name if latest_usage.user else '',
            'user_real_name': latest_usage.user.real_name if latest_usage.user else '',
            'device_id': latest_usage.device_id,
            'device_name': latest_usage.device.name if latest_usage.device else '',
            'business_device_id': latest_usage.device.business_device_id if latest_usage.device else '',
            'activated_at': latest_usage.activated_at.strftime('%Y-%m-%d %H:%M') if latest_usage.activated_at else '',
        }

    return {
        'id': card.id,
        'batch_tag': card.batch_tag,
        'generation_note': card.generation_note or '',
        'admin_note': card.admin_note or '',
        'card_code': _decrypt_card_code(card),
        'category': card.card_name_snapshot or (card.category.name if card.category else ''),
        'duration_value': card.duration_value_snapshot or (card.category.duration_value if card.category else 0),
        'duration_unit': card.duration_unit_snapshot or (card.category.duration_unit if card.category else 'day'),
        'duration_days': card.duration_days_snapshot or (card.category.duration_days if card.category else 0),
        'batch': card.batch_tag,
        'activation_limit': limit,
        'used_count': used_count,
        'remaining_count': remaining,
        'is_used': remaining <= 0 and used_count > 0,
        'is_disabled': card.is_disabled,
        'status': status,
        'status_label': status_label,
        'latest_usage': usage,
        'used_by': card.used_by_user.login_name if card.used_by_user else None,
        'used_by_real_name': card.used_by_user.real_name if card.used_by_user else None,
        'used_at': card.used_at.strftime('%Y-%m-%d %H:%M') if card.used_at else None,
        'create_time': card.create_date_time.strftime('%Y-%m-%d %H:%M') if card.create_date_time else None,
        'disabled_at': card.disabled_at.strftime('%Y-%m-%d %H:%M') if card.disabled_at else None,
        'disabled_reason': card.disabled_reason or '',
    }

admin_bp = Blueprint('admin', __name__, template_folder='../templates')

login_manager_cfg = None

_USER_ALLOWED_ENDPOINTS = {
    'admin.dashboard',
    'admin.logout',
    'admin.change_password_page',
    'admin.api_change_password',
    'admin.collection_records_page',
    'admin.api_collection_records',
    'admin.api_collection_export',
    'admin.inspection_records_page',
    'admin.api_inspection_records',
    'admin.api_inspection_export',
    'admin.monitor_board_page',
    'admin.api_monitor_snapshot',
    'admin.api_admin_measurement_start',
    'admin.api_admin_measurement_action',
    'admin.api_admin_monitor_reports',
    'admin.api_admin_monitor_session_detail',
    'admin.api_admin_monitor_report_export',
    'admin.api_monitor_stream',
    'admin.device_bindings_page',
    'admin.api_admin_my_device_statuses',
    'admin.api_admin_activate_device',
    'admin.device_detail_page',
    'admin.api_device_bindings',
    'admin.api_device_history',
    'admin.api_device_activation_records',
    'admin.api_device_export',
    'admin.api_device_live',
    'admin.api_device_self_unbind',
    'admin.api_device_bind_new',
    'admin.share_invitations_page',
    'admin.api_share_invite_count',
    'admin.api_device_share',
    'admin.api_device_share_batch',
    'admin.api_device_share_list',
    'admin.api_device_share_revoke',
    'admin.api_device_share_invite_cancel',
    'admin.api_share_invitations',
    'admin.api_share_invite_accept',
    'admin.api_share_invite_reject',
}


_MONITOR_SNAPSHOT_CACHE_TTL_SEC = 2.8
_monitor_snapshot_cache_lock = threading.Lock()
_monitor_snapshot_cache: dict[tuple[str, int], dict] = {}


def _invalidate_monitor_snapshot_cache() -> None:
    with _monitor_snapshot_cache_lock:
        _monitor_snapshot_cache.clear()


@admin_bp.record_once
def on_register(state):
    state.app.config.setdefault('LOGIN_VIEW', 'admin.login')
    from extensions import login_manager
    login_manager.login_view = 'admin.login'


@admin_bp.before_request
def enforce_admin_access():
    public_endpoints = {
        'admin.login',
        'admin.forgot_password_page',
        'admin.api_send_verification_code',
        'admin.api_reset_password',
    }
    if request.endpoint in public_endpoints:
        return None
    if not current_user.is_authenticated:
        if request.path.startswith('/api/admin/'):
            return jsonify(flag=False, msg=ui_message('auth.login_required')), 401
        return redirect(url_for('admin.login'))
    if current_user.is_admin:
        return None
    if request.endpoint in _USER_ALLOWED_ENDPOINTS:
        return None
    if request.path.startswith('/api/admin/'):
        return jsonify(flag=False, msg=ui_message('auth.admin_required')), 403
    return redirect(url_for('admin.login'))


# ─── Auth ──────────────────────────────────────────────────────

@admin_bp.route('/login', methods=['GET', 'POST'])
def login():
    if request.method == 'GET':
        return render_template('login.html')

    login_name = request.form.get('login_name', '').strip()
    password = request.form.get('password', '').strip()
    if not login_name or not password:
        flash(ui_message('auth.credentials_required'), 'danger')
        return render_template('login.html')

    rate_key = (request.remote_addr or '-', login_name.lower())
    retry_after = login_attempts.retry_after(rate_key)
    if retry_after:
        flash(ui_message('auth.login_rate_limited', seconds=retry_after), 'danger')
        return render_template('login.html'), 429

    # Support login by account or email
    user = User.query.filter_by(login_name=login_name, is_deleted=False).first()
    if not user and '@' in login_name:
        user = User.query.filter_by(email=login_name, is_deleted=False).first()
    if not user:
        login_attempts.record_failure(rate_key)
        flash(ui_message('auth.user_not_found'), 'danger')
        return render_template('login.html')
    if user.status == 3:
        flash(ui_message('auth.user_disabled'), 'danger')
        return render_template('login.html')
    if not verify_password(user.password, password):
        login_attempts.record_failure(rate_key)
        flash(ui_message('auth.password_incorrect'), 'danger')
        return render_template('login.html')
    login_attempts.clear(rate_key)
    if needs_password_upgrade(user.password):
        user.password = hash_password(password)
        user.update_date_time = datetime.now(timezone.utc)
        db.session.commit()

    login_user(user)
    if user.is_admin:
        return redirect(url_for('admin.dashboard'))
    # 普通用户网页端默认进入本人巡检记录；侧栏同时提供本人数据看板和密码修改。
    return redirect(url_for('admin.inspection_records_page'))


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

    attempt_key = (request.remote_addr or '-', email.lower())
    retry_after = verification_attempts.retry_after(attempt_key)
    if retry_after:
        return jsonify(flag=False, msg=f'验证码尝试次数过多，请 {retry_after} 秒后再试'), 429

    vc = VerificationCode.query.filter_by(email=email, code=code, used=False).order_by(
        VerificationCode.created_at.desc()).first()
    if not vc:
        verification_attempts.record_failure(attempt_key)
        return jsonify(flag=False, msg='验证码无效')
    if vc.is_expired:
        verification_attempts.record_failure(attempt_key)
        return jsonify(flag=False, msg='验证码已过期，请重新获取')

    user = User.query.filter_by(email=email, is_deleted=False).first()
    if not user:
        return jsonify(flag=False, msg='用户不存在')

    user.password = hash_password(new_pwd)
    user.update_date_time = datetime.now(timezone.utc)
    vc.used = True
    verification_attempts.clear(attempt_key)
    db.session.commit()

    return jsonify(flag=True, msg='密码重置成功，请使用新密码登录')


@admin_bp.route('/admin')
@login_required
def dashboard():
    if not current_user.is_admin:
        return redirect(url_for('admin.collection_records_page'))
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

    include_deleted = request.args.get('include_deleted', '1') != '0'
    query = User.query
    if not include_deleted:
        query = query.filter_by(is_deleted=False)
    if keyword:
        query = query.filter(
            db.or_(
                User.login_name.contains(keyword),
                User.original_login_name.contains(keyword),
                User.real_name.contains(keyword),
            )
        )
    pagination = query.order_by(User.id.desc()).paginate(page=page, per_page=per_page, error_out=False)
    items = []
    for u in pagination.items:
        items.append({
            'id': u.id,
            'login_name': u.display_login_name,
            'internal_login_name': u.login_name,
            'original_login_name': u.original_login_name or '',
            'real_name': u.real_name,
            'email': u.email, 'status': u.status, 'status_name': u.status_name,
            'is_admin': u.is_admin,
            'is_deleted': u.is_deleted,
            'deleted_at': u.deleted_at.strftime('%Y-%m-%d %H:%M') if u.deleted_at else '',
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

    if User.query.filter_by(login_name=login_name, is_deleted=False).first():
        return jsonify(flag=False, msg='用户名已存在')

    user = User(login_name=login_name, real_name=real_name, email=email,
                password=hash_password(password), status=status)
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
        user.password = hash_password(new_pwd)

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
    if user.is_deleted:
        return jsonify(flag=False, msg='账号已删除，请先执行恢复')
    user.status = 2
    user.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='已启用')


@admin_bp.route('/api/admin/users/<int:user_id>/delete', methods=['POST', 'DELETE'])
@login_required
def api_user_delete(user_id):
    if user_id == current_user.id:
        return jsonify(flag=False, msg='不能删除当前登录账号')

    user = User.query.get_or_404(user_id)
    try:
        hard_delete_user_account(user)
        db.session.delete(user)
        db.session.commit()
        return jsonify(flag=True, msg='用户及相关数据已删除')
    except Exception as e:
        db.session.rollback()
        current_app.logger.exception('admin hard delete failed for user_id=%s', user_id)
        return jsonify(flag=False, msg=f'删除用户失败: {str(e)}'), 500


@admin_bp.route('/api/admin/users/<int:user_id>/restore', methods=['POST'])
@login_required
def api_user_restore(user_id):
    user = User.query.get_or_404(user_id)
    if not user.is_deleted:
        return jsonify(flag=False, msg='账号未删除，无需恢复')

    now = datetime.now(timezone.utc)
    restore_login_name = user.original_login_name or user.login_name
    conflict = User.query.filter(
        User.id != user.id,
        User.login_name == restore_login_name,
    ).first()
    if conflict:
        return jsonify(
            flag=False,
            msg=f'无法还原原账号：账号名 [{restore_login_name}] 已被其他账号占用',
        )

    deleted_login_name = user.login_name
    restored_login_name = user.restore_login_name(now)
    move_user_scoped_string_data(deleted_login_name, restored_login_name, now)

    roles = UserRole.query.filter_by(user_id=user.id).all()
    if roles:
        for role in roles:
            role.is_deleted = False
            role.update_date_time = now
    else:
        db.session.add(UserRole(user_id=user.id, role_id=2))

    db.session.commit()
    return jsonify(flag=True, msg='账号已恢复')


@admin_bp.route('/api/admin/users/<int:user_id>/upload_limits', methods=['GET'])
@login_required
def api_user_upload_limits_get(user_id):
    user = User.query.get_or_404(user_id)
    if user.is_deleted:
        return jsonify(flag=False, msg='账号已删除，不能配置上传限制'), 400
    profile = get_user_profile_config(user.id, include_global_defaults=False)
    global_defaults = _get_global_capacity_limits()
    overrides = {field: profile.get(field, 0) for field in _UPLOAD_LIMIT_FIELDS}
    effective = {
        field: overrides[field] if overrides[field] > 0 else global_defaults.get(field, 0)
        for field in _UPLOAD_LIMIT_FIELDS
    }
    return jsonify(
        flag=True,
        data={
            'user_id': user.id,
            'login_name': user.display_login_name,
            **overrides,
            'GlobalDefaults': global_defaults,
            'EffectiveLimits': effective,
        },
    )


@admin_bp.route('/api/admin/users/<int:user_id>/upload_limits', methods=['PUT'])
@login_required
def api_user_upload_limits_save(user_id):
    user = User.query.get_or_404(user_id)
    if user.is_deleted:
        return jsonify(flag=False, msg='账号已删除，不能配置上传限制'), 400
    data = request.get_json(silent=True) or {}
    payload = {}
    for field, (label, max_value) in _UPLOAD_LIMIT_FIELDS.items():
        try:
            limit = int(data.get(field))
        except (TypeError, ValueError):
            return jsonify(flag=False, msg=f'{label}必须是整数'), 400
        if limit < 0 or limit > max_value:
            return jsonify(flag=False, msg=f'{label}必须在 0 到 {max_value} 之间'), 400
        payload[field] = limit

    # 修改时间：2026-07-06  修改原因：上传配置数量和单配置数据记录上限由管理员在网页后台按账号配置，普通用户只能随账号配置同步读取。
    saved = upsert_admin_managed_profile_config(
        user.id,
        payload,
    )
    if saved is None:
        return jsonify(flag=False, msg='上传限制配置无效'), 400
    db.session.commit()
    try:
        from data_quota import clear_quota_cache
        clear_quota_cache()
    except Exception:
        current_app.logger.exception('clear quota cache failed after user capacity limit update')
    return jsonify(
        flag=True,
        msg='上传限制已保存',
        data={
            'user_id': user.id,
            'login_name': user.display_login_name,
            **{field: saved.get(field, 0) for field in _UPLOAD_LIMIT_FIELDS},
        },
    )


@admin_bp.route('/api/admin/users/all', methods=['GET'])
@login_required
def api_all_users():
    if current_user.is_admin:
        users = User.query.filter_by(is_deleted=False, status=2).all()
    else:
        users = [current_user]
    return jsonify(flag=True, data=[{'id': u.id, 'login_name': u.login_name, 'real_name': u.real_name} for u in users])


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
    if not verify_password(current_user.password, orig):
        return jsonify(flag=False, msg='原密码错误')
    if verify_password(current_user.password, new_pwd):
        return jsonify(flag=False, msg='新密码不能与原密码相同')

    current_user.password = hash_password(new_pwd)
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
        'is_published': bool(l.is_published),
        'published_at': l.published_at.strftime('%Y-%m-%d %H:%M') if l.published_at else '',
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


@admin_bp.route('/api/admin/languages/publish/<uid>', methods=['POST'])
@login_required
def api_language_publish(uid):
    return _publish_config_item(Language, uid)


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
        'is_published': bool(c.is_published),
        'published_at': c.published_at.strftime('%Y-%m-%d %H:%M') if c.published_at else '',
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


@admin_bp.route('/api/admin/configs/publish/<uid>', methods=['POST'])
@login_required
def api_config_publish(uid):
    return _publish_config_item(SettingConfig, uid)


# ─── Error Log Management ─────────────────────────────────────

def _admin_required_response(json_response=False):
    if current_user.is_admin:
        return None
    if json_response:
        return jsonify(flag=False, msg='仅管理员可访问'), 403
    flash('仅管理员可访问', 'danger')
    return redirect(url_for('admin.dashboard'))


def _run_log_dir():
    return os.path.join(current_app.config['BASE_DIR'], 'logs')


def _safe_run_log_path(file_name: str):
    safe_name = os.path.basename(file_name or '')
    if not safe_name or safe_name != file_name:
        return None
    if not re.match(r'^[A-Za-z0-9_.-]+\.log(\.[A-Za-z0-9_.-]+)?$', safe_name):
        return None
    file_path = os.path.abspath(os.path.join(_run_log_dir(), safe_name))
    log_dir = os.path.abspath(_run_log_dir())
    if not file_path.startswith(log_dir + os.sep):
        return None
    return file_path


def _format_file_time(ts: float) -> str:
    return datetime.fromtimestamp(ts).strftime('%Y-%m-%d %H:%M:%S')


def _list_run_log_files():
    log_dir = _run_log_dir()
    files = []
    if os.path.isdir(log_dir):
        for file_name in os.listdir(log_dir):
            file_path = _safe_run_log_path(file_name)
            if not file_path or not os.path.isfile(file_path):
                continue
            stat = os.stat(file_path)
            files.append({
                'file_name': file_name,
                'file_size': stat.st_size,
                'modified_time': _format_file_time(stat.st_mtime),
                'modified_timestamp': stat.st_mtime,
            })
    files.sort(key=lambda item: item['modified_timestamp'], reverse=True)
    return files


def _delete_run_log_files(file_names):
    deleted = []
    failed = []
    for file_name in file_names:
        file_path = _safe_run_log_path(file_name)
        if not file_path or not os.path.isfile(file_path):
            failed.append({'file_name': file_name, 'msg': '文件不存在'})
            continue
        try:
            os.remove(file_path)
            deleted.append(file_name)
        except OSError as exc:
            failed.append({'file_name': file_name, 'msg': str(exc)})
    return deleted, failed

@admin_bp.route('/error_logs')
@login_required
def error_log_list():
    denied = _admin_required_response()
    if denied:
        return denied
    return render_template('error_logs.html')


@admin_bp.route('/api/admin/error_logs', methods=['GET'])
@login_required
def api_error_log_list():
    denied = _admin_required_response(json_response=True)
    if denied:
        return denied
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
    denied = _admin_required_response(json_response=True)
    if denied:
        return denied
    log = ErrorLog.query.get_or_404(log_id)
    log_dir = current_app.config['ERROR_LOG_DIR']
    file_path = os.path.join(log_dir, log.file_path)
    if not os.path.isfile(file_path):
        return jsonify(flag=False, msg='文件不存在'), 404
    return send_file(file_path, as_attachment=True, download_name=log.file_name)


@admin_bp.route('/api/admin/error_logs/<int:log_id>/process', methods=['POST'])
@login_required
def api_error_log_process(log_id):
    denied = _admin_required_response(json_response=True)
    if denied:
        return denied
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
    denied = _admin_required_response(json_response=True)
    if denied:
        return denied
    log = ErrorLog.query.get_or_404(log_id)
    log.is_processed = False
    log.processed_time = None
    log.processed_remark = None
    db.session.commit()
    return jsonify(flag=True, msg='已标记为未处理')


# ─── Runtime Log Management ───────────────────────────────────

@admin_bp.route('/run_logs')
@login_required
def run_log_list():
    denied = _admin_required_response()
    if denied:
        return denied
    return render_template('run_logs.html')


@admin_bp.route('/api/admin/run_logs', methods=['GET'])
@login_required
def api_run_log_list():
    denied = _admin_required_response(json_response=True)
    if denied:
        return denied

    log_dir = _run_log_dir()
    page = max(request.args.get('page', 1, type=int) or 1, 1)
    per_page = request.args.get('per_page', 20, type=int) or 20
    per_page = min(max(per_page, 1), 100)
    files = _list_run_log_files()
    total = len(files)
    pages = (total + per_page - 1) // per_page if total else 0
    if pages and page > pages:
        page = pages
    start = (page - 1) * per_page
    items = files[start:start + per_page]
    for item in items:
        item.pop('modified_timestamp', None)
    return jsonify(
        flag=True,
        data=items,
        total=total,
        pages=pages,
        page=page,
        per_page=per_page,
        log_dir=log_dir,
    )


@admin_bp.route('/api/admin/run_logs/<path:file_name>/download')
@login_required
def api_run_log_download(file_name):
    denied = _admin_required_response(json_response=True)
    if denied:
        return denied

    file_path = _safe_run_log_path(file_name)
    if not file_path or not os.path.isfile(file_path):
        return jsonify(flag=False, msg='文件不存在'), 404
    current_app.logger.info(
        'run log downloaded admin_user_id=%s login_name=%s file_name=%s',
        current_user.id,
        current_user.login_name,
        file_name,
    )
    return send_file(file_path, as_attachment=True, download_name=file_name)


@admin_bp.route('/api/admin/run_logs/<path:file_name>/delete', methods=['POST'])
@login_required
def api_run_log_delete(file_name):
    denied = _admin_required_response(json_response=True)
    if denied:
        return denied

    deleted, failed = _delete_run_log_files([file_name])
    if not deleted:
        status = 404 if failed and failed[0].get('msg') == '文件不存在' else 400
        return jsonify(flag=False, msg=failed[0]['msg'] if failed else '删除失败', failed=failed), status
    current_app.logger.info(
        'run log deleted admin_user_id=%s login_name=%s file_name=%s',
        current_user.id,
        current_user.login_name,
        file_name,
    )
    return jsonify(flag=True, msg='删除成功', deleted=deleted, failed=failed)


@admin_bp.route('/api/admin/run_logs/batch_delete', methods=['POST'])
@login_required
def api_run_log_batch_delete():
    denied = _admin_required_response(json_response=True)
    if denied:
        return denied

    data = request.get_json(silent=True) or {}
    file_names = data.get('file_names') or []
    if not isinstance(file_names, list):
        return jsonify(flag=False, msg='参数错误'), 400
    file_names = list(dict.fromkeys(str(name).strip() for name in file_names if str(name).strip()))
    if not file_names:
        return jsonify(flag=False, msg='请选择要删除的日志文件'), 400

    deleted, failed = _delete_run_log_files(file_names)
    if deleted:
        current_app.logger.info(
            'run logs batch deleted admin_user_id=%s login_name=%s count=%s files=%s',
            current_user.id,
            current_user.login_name,
            len(deleted),
            ','.join(deleted),
        )
    return jsonify(
        flag=bool(deleted) and not failed,
        msg='删除完成' if deleted else '删除失败',
        deleted=deleted,
        failed=failed,
    ), (200 if deleted else 400)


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


@admin_bp.route('/capacity_limits')
@login_required
def capacity_limits_page():
    # 修改时间：2026-07-06  修改原因：容量限制从用户管理迁移到系统设置菜单，统一维护全局默认和用户覆盖值。
    if not current_user.is_admin:
        flash('权限不足', 'danger')
        return redirect(url_for('admin.dashboard'))
    return render_template('capacity_limits.html')


def _get_global_capacity_limits():
    result = {}
    for field, (category, key, _label, _max_value) in _GLOBAL_CAPACITY_LIMIT_CONFIG.items():
        row = SystemConfig.query.filter_by(category=category, key=key).first()
        try:
            result[field] = max(0, int(row.value)) if row and row.value is not None else 0
        except (TypeError, ValueError):
            result[field] = 0
    return result


def _capacity_overrides_from_profile(profile):
    return {
        field: _safe_capacity_int(profile.get(field))
        for field in _UPLOAD_LIMIT_FIELDS
        if _safe_capacity_int(profile.get(field)) > 0
    }


def _safe_capacity_int(value):
    try:
        parsed = int(value)
    except (TypeError, ValueError):
        return 0
    return parsed if parsed > 0 else 0


def _serialize_capacity_override_user(user, profile):
    global_defaults = _get_global_capacity_limits()
    overrides = {field: _safe_capacity_int(profile.get(field)) for field in _UPLOAD_LIMIT_FIELDS}
    effective = {
        field: overrides[field] if overrides[field] > 0 else global_defaults.get(field, 0)
        for field in _UPLOAD_LIMIT_FIELDS
    }
    return {
        'user_id': user.id,
        'login_name': user.display_login_name,
        'real_name': user.real_name,
        'status': user.status,
        **overrides,
        'GlobalDefaults': global_defaults,
        'EffectiveLimits': effective,
        'HasOverride': any(value > 0 for value in overrides.values()),
    }


def _safe_rate_limit_ms(value):
    try:
        parsed = int(value)
    except (TypeError, ValueError):
        return 0
    return parsed if parsed > 0 else 0


def _get_global_rate_limit_ms():
    row = SystemConfig.query.filter_by(category='upload_rate_limit', key='global_ms').first()
    return _safe_rate_limit_ms(row.value if row else None)


def _get_user_rate_limit_config(user_id):
    return SystemConfig.query.filter_by(
        category='upload_rate_limit',
        key=f'user_{user_id}_ms',
    ).first()


def _serialize_rate_limit_user(user, cfg=None, global_ms=None):
    if cfg is None:
        cfg = _get_user_rate_limit_config(user.id)
    if global_ms is None:
        global_ms = _get_global_rate_limit_ms()
    has_override = cfg is not None
    override_ms = _safe_rate_limit_ms(cfg.value) if has_override else 0
    return {
        'userId': user.id,
        'user_id': user.id,
        'loginName': user.display_login_name,
        'login_name': user.display_login_name,
        'realName': user.real_name or '',
        'real_name': user.real_name or '',
        'limitMs': override_ms,
        'limit_ms': override_ms,
        'globalMs': global_ms,
        'global_ms': global_ms,
        'effectiveMs': override_ms if has_override else global_ms,
        'effective_ms': override_ms if has_override else global_ms,
        'HasOverride': has_override,
        'hasOverride': has_override,
    }


@admin_bp.route('/membership/usage-capacity')
@login_required
def membership_usage_capacity_page():
    if not current_user.is_admin:
        flash('权限不足', 'danger')
        return redirect(url_for('admin.dashboard'))
    return render_template('membership_usage_capacity.html')


def _device_connection_expr():
    return db.func.lower(db.func.coalesce(Device.connection_type, ''))


def _bound_device_base_query(user_id):
    return (
        db.session.query(Device)
        .join(DeviceBinding, DeviceBinding.device_id == Device.id)
        .filter(
            DeviceBinding.user_id == user_id,
            DeviceBinding.is_deleted == False,
            Device.is_deleted == False,
        )
    )


def _local_serial_device_filter():
    return (
        Device.local_device_id.isnot(None),
        _device_connection_expr() != 'bluetooth',
    )


def _local_bluetooth_device_filter():
    return (
        Device.local_device_id.isnot(None),
        _device_connection_expr() == 'bluetooth',
    )


def _remote_device_filter():
    return (Device.local_device_id.is_(None),)


def _count_bound_devices(user_id, filters):
    return int(
        _bound_device_base_query(user_id)
        .filter(*filters)
        .with_entities(db.func.count(db.distinct(Device.id)))
        .scalar()
        or 0
    )


def _inspection_config_key_expr():
    return db.func.coalesce(
        db.cast(DataInspectionPoint.mt_code, db.String),
        DataInspectionPoint.show_name,
        DataInspectionPoint.uid,
    )


def _count_inspection_configs(user_code):
    return int(
        db.session.query(db.func.count(db.distinct(_inspection_config_key_expr())))
        .filter(
            DataInspectionPoint.user_code == user_code,
            DataInspectionPoint.is_deleted == False,
        )
        .scalar()
        or 0
    )


def _count_local_collection_packets(user_code):
    normal_count = (
        db.session.query(db.func.count(DataCollectionPacket.id))
        .join(DataCollectionRecord, DataCollectionPacket.data_collection_record_uid == DataCollectionRecord.uid)
        .filter(
            DataCollectionRecord.user_code == user_code,
            DataCollectionRecord.is_deleted == False,
            DataCollectionPacket.is_deleted == False,
        )
        .scalar()
        or 0
    )
    raw_count = (
        db.session.query(db.func.count(RawDataCollectionPacket.id))
        .join(RawDataCollectionRecord, RawDataCollectionPacket.raw_data_collection_record_uid == RawDataCollectionRecord.uid)
        .filter(
            RawDataCollectionRecord.user_code == user_code,
            RawDataCollectionRecord.is_deleted == False,
            RawDataCollectionPacket.is_deleted == False,
        )
        .scalar()
        or 0
    )
    return int(normal_count) + int(raw_count)


def _count_inspection_packets(user_code):
    return int(
        db.session.query(db.func.count(DataInspectionPacket.id))
        .join(DataInspectionPoint, DataInspectionPacket.data_inspection_point_uid == DataInspectionPoint.uid)
        .filter(
            DataInspectionPoint.user_code == user_code,
            DataInspectionPoint.is_deleted == False,
            DataInspectionPacket.is_deleted == False,
        )
        .scalar()
        or 0
    )


def _bound_business_device_ids(user_id):
    rows = (
        _bound_device_base_query(user_id)
        .with_entities(Device.business_device_id)
        .distinct()
        .all()
    )
    return [row[0] for row in rows if row[0]]


def _count_bound_measurements(user_id):
    device_ids = [
        row[0]
        for row in _bound_device_base_query(user_id)
        .with_entities(Device.id)
        .distinct()
        .all()
    ]
    if not device_ids:
        return 0
    return int(
        db.session.query(db.func.sum(MonitorMeasurementSession.record_count))
        .filter(
            MonitorMeasurementSession.device_id.in_(device_ids),
            MonitorMeasurementSession.is_deleted == False,
        )
        .scalar()
        or 0
    )


def _usage_record_summary(user):
    local_packets = _count_local_collection_packets(user.login_name)
    inspection_packets = _count_inspection_packets(user.login_name)
    measurement_packets = _count_bound_measurements(user.id)
    total = local_packets + inspection_packets + measurement_packets
    return {
        'local_collection_records': local_packets,
        'remote_measurement_records': measurement_packets,
        'inspection_records': inspection_packets,
        'total_records': total,
    }


def _serialize_usage_capacity_user(user):
    record_summary = _usage_record_summary(user)
    return {
        'user_id': user.id,
        'login_name': user.display_login_name,
        'real_name': user.real_name,
        'email': user.email,
        'status_name': user.status_name,
        'local_serial_devices': _count_bound_devices(user.id, _local_serial_device_filter()),
        'local_bluetooth_devices': _count_bound_devices(user.id, _local_bluetooth_device_filter()),
        'remote_devices': _count_bound_devices(user.id, _remote_device_filter()),
        'inspection_configs': _count_inspection_configs(user.login_name),
        **record_summary,
    }


def _format_admin_dt(value):
    if isinstance(value, str):
        return value
    return value.strftime('%Y-%m-%d %H:%M:%S') if value else ''


def _measurement_count_by_business_id(business_ids):
    if not business_ids:
        return {}
    rows = (
        db.session.query(
            Device.business_device_id,
            db.func.sum(MonitorMeasurementSession.record_count),
        )
        .join(MonitorMeasurementSession, MonitorMeasurementSession.device_id == Device.id)
        .filter(
            Device.business_device_id.in_(business_ids),
            Device.is_deleted == False,
            MonitorMeasurementSession.is_deleted == False,
        )
        .group_by(Device.business_device_id)
        .all()
    )
    return {row[0]: int(row[1] or 0) for row in rows}


def _usage_device_details(user_id, filters):
    rows = (
        db.session.query(Device, DeviceBinding, DeviceStreamMeta)
        .join(DeviceBinding, DeviceBinding.device_id == Device.id)
        .outerjoin(DeviceStreamMeta, DeviceStreamMeta.device_id == Device.id)
        .filter(
            DeviceBinding.user_id == user_id,
            DeviceBinding.is_deleted == False,
            Device.is_deleted == False,
            *filters,
        )
        .order_by(DeviceBinding.create_date_time.desc())
        .all()
    )
    measurement_counts = _measurement_count_by_business_id([device.business_device_id for device, _binding, _stream in rows])
    return [
        {
            'device_id': device.id,
            'name': device.name,
            'business_device_id': device.business_device_id,
            'hardware_id': device.hardware_id or '',
            'source_type': device.source_type,
            'connection_type': device.connection_type or '',
            'local_device_id': device.local_device_id or '',
            'binding_source': binding.binding_source,
            'is_owner': binding.is_owner,
            'bind_time': _format_admin_dt(binding.create_date_time),
            'stream_total_packets': int(stream.total_packets or 0) if stream else 0,
            'measurement_records': measurement_counts.get(device.business_device_id, 0),
            'last_data_time': _format_admin_dt(stream.last_data_time) if stream else '',
        }
        for device, binding, stream in rows
    ]


def _usage_inspection_details(user):
    key_expr = _inspection_config_key_expr()
    rows = (
        db.session.query(
            key_expr.label('config_key'),
            db.func.max(DataInspectionPoint.show_name).label('show_name'),
            db.func.max(DataInspectionPoint.mt_name).label('mt_name'),
            db.func.count(db.distinct(DataInspectionPoint.id)).label('point_count'),
            db.func.count(DataInspectionPacket.id).label('packet_count'),
            db.func.max(DataInspectionPoint.update_date_time).label('updated_at'),
        )
        .outerjoin(DataInspectionPacket, DataInspectionPacket.data_inspection_point_uid == DataInspectionPoint.uid)
        .filter(
            DataInspectionPoint.user_code == user.login_name,
            DataInspectionPoint.is_deleted == False,
        )
        .group_by(key_expr)
        .order_by(db.func.count(DataInspectionPacket.id).desc())
        .all()
    )
    return [
        {
            'config_key': row.config_key,
            'show_name': row.show_name or '',
            'mt_name': row.mt_name or '',
            'point_count': int(row.point_count or 0),
            'record_count': int(row.packet_count or 0),
            'updated_at': _format_admin_dt(row.updated_at),
        }
        for row in rows
    ]


def _usage_record_details(user):
    business_ids = _bound_business_device_ids(user.id)
    normal_local = int(
        db.session.query(db.func.count(DataCollectionPacket.id))
        .join(DataCollectionRecord, DataCollectionPacket.data_collection_record_uid == DataCollectionRecord.uid)
        .filter(
            DataCollectionRecord.user_code == user.login_name,
            DataCollectionRecord.is_deleted == False,
            DataCollectionPacket.is_deleted == False,
        )
        .scalar()
        or 0
    )
    raw_local = int(
        db.session.query(db.func.count(RawDataCollectionPacket.id))
        .join(RawDataCollectionRecord, RawDataCollectionPacket.raw_data_collection_record_uid == RawDataCollectionRecord.uid)
        .filter(
            RawDataCollectionRecord.user_code == user.login_name,
            RawDataCollectionRecord.is_deleted == False,
            RawDataCollectionPacket.is_deleted == False,
        )
        .scalar()
        or 0
    )
    remote_measurements = _count_bound_measurements(user.id)
    inspection_packets = _count_inspection_packets(user.login_name)
    return [
        {'name': '本地采集记录', 'count': normal_local, 'description': 'DataCollectionPacket'},
        {'name': '原始本地采集记录', 'count': raw_local, 'description': 'RawDataCollectionPacket'},
        {'name': '远程/看板测量记录', 'count': remote_measurements, 'description': f'会话 SQLite，绑定设备 {len(business_ids)} 个'},
        {'name': '巡检采集记录', 'count': inspection_packets, 'description': 'DataInspectionPacket'},
    ]


@admin_bp.route('/api/admin/membership/usage-capacity', methods=['GET'])
@login_required
def api_membership_usage_capacity():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    page = request.args.get('page', 1, type=int)
    per_page = request.args.get('per_page', 20, type=int)
    keyword = (request.args.get('keyword') or '').strip()
    query = User.query.filter(User.is_deleted == False)
    if keyword:
        like = f'%{keyword}%'
        query = query.filter(
            db.or_(
                User.login_name.like(like),
                User.real_name.like(like),
                User.email.like(like),
            )
        )
    pagination = query.order_by(User.id.desc()).paginate(page=page, per_page=per_page, error_out=False)
    return jsonify(
        flag=True,
        data=[_serialize_usage_capacity_user(user) for user in pagination.items],
        total=pagination.total,
        pages=pagination.pages,
    )


@admin_bp.route('/api/admin/membership/usage-capacity/<int:user_id>/details', methods=['GET'])
@login_required
def api_membership_usage_capacity_details(user_id):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    user = User.query.filter_by(id=user_id, is_deleted=False).first_or_404()
    detail_type = (request.args.get('type') or '').strip()
    detail_map = {
        'local_serial': ('基于串口的本地采集设备', lambda: _usage_device_details(user.id, _local_serial_device_filter())),
        'local_bluetooth': ('基于蓝牙的本地采集设备', lambda: _usage_device_details(user.id, _local_bluetooth_device_filter())),
        'remote_devices': ('远程采集设备', lambda: _usage_device_details(user.id, _remote_device_filter())),
        'inspection_configs': ('巡检采集配置', lambda: _usage_inspection_details(user)),
        'total_records': ('总记录数', lambda: _usage_record_details(user)),
    }
    if detail_type not in detail_map:
        return jsonify(flag=False, msg='明细类型无效'), 400
    title, loader = detail_map[detail_type]
    return jsonify(
        flag=True,
        data={
            'title': title,
            'user': {
                'id': user.id,
                'login_name': user.display_login_name,
                'real_name': user.real_name,
            },
            'items': loader(),
        },
    )


def _upsert_system_config(category, key, value, description):
    row = SystemConfig.query.filter_by(category=category, key=key).first()
    if row:
        row.value = str(value)
        row.description = description
        row.update_date_time = datetime.now(timezone.utc)
    else:
        db.session.add(SystemConfig(
            category=category,
            key=key,
            value=str(value),
            description=description,
        ))


@admin_bp.route('/api/admin/capacity_limits/global', methods=['GET'])
@login_required
def api_get_global_capacity_limits():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    return jsonify(flag=True, data=_get_global_capacity_limits())


@admin_bp.route('/api/admin/capacity_limits/global', methods=['PUT'])
@login_required
def api_save_global_capacity_limits():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    data = request.get_json(silent=True) or {}
    saved = {}
    for field, (category, key, label, max_value) in _GLOBAL_CAPACITY_LIMIT_CONFIG.items():
        try:
            limit = int(data.get(field))
        except (TypeError, ValueError):
            return jsonify(flag=False, msg=f'{label}必须是整数'), 400
        if limit < 0 or limit > max_value:
            return jsonify(flag=False, msg=f'{label}必须在 0 到 {max_value} 之间'), 400
        _upsert_system_config(category, key, limit, f'容量限制：{label}')
        saved[field] = limit
    db.session.commit()
    try:
        from data_quota import clear_quota_cache
        clear_quota_cache()
    except Exception:
        current_app.logger.exception('clear quota cache failed after global capacity limit update')
    return jsonify(flag=True, msg='容量限制全局默认已保存', data=saved)


@admin_bp.route('/api/admin/capacity_limits/user_overrides', methods=['GET'])
@login_required
def api_capacity_limit_user_overrides():
    # 修改时间：2026-07-07  修改原因：容量限制页面只展示已单独设置的用户，默认继承全局的账号不列表展示。
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    items = []
    rows = UserProfileConfig.query.filter_by(is_deleted=False).order_by(UserProfileConfig.update_date_time.desc()).all()
    for row in rows:
        try:
            profile = json.loads(row.config_json or '{}')
        except Exception:
            profile = {}
        if not isinstance(profile, dict) or not _capacity_overrides_from_profile(profile):
            continue
        user = User.query.filter_by(id=row.user_id, is_deleted=False).first()
        if not user:
            continue
        items.append(_serialize_capacity_override_user(user, profile))
    return jsonify(flag=True, data=items)


@admin_bp.route('/api/admin/capacity_limits/users/search', methods=['GET'])
@login_required
def api_capacity_limit_user_search():
    # 修改时间：2026-07-07  修改原因：新增按账号搜索后添加用户单独容量限制，避免默认账号全部展示。
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    keyword = (request.args.get('keyword') or '').strip()
    if not keyword:
        return jsonify(flag=True, data=[])
    query = User.query.filter(User.is_deleted == False)
    like = f'%{keyword}%'
    query = query.filter((User.login_name.like(like)) | (User.real_name.like(like)))
    users = query.order_by(User.id.asc()).limit(10).all()
    data = []
    for user in users:
        profile = get_user_profile_config(user.id, include_global_defaults=False)
        data.append(_serialize_capacity_override_user(user, profile))
    return jsonify(flag=True, data=data)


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


@admin_bp.route('/api/admin/system_settings/api_docs', methods=['GET', 'POST'])
@login_required
def api_docs_settings():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    row = SystemConfig.query.filter_by(
        category='security_settings', key='api_docs_enabled'
    ).first()
    if request.method == 'GET':
        enabled = (
            str(row.value).lower() == 'true'
            if row is not None
            else bool(current_app.config.get('API_DOCS_ENABLED', False))
        )
        return jsonify(flag=True, data={'enabled': enabled})

    data = request.get_json(silent=True) or {}
    enabled = data.get('enabled') is True
    value = 'true' if enabled else 'false'
    if row:
        row.value = value
        row.update_date_time = datetime.now(timezone.utc)
    else:
        db.session.add(SystemConfig(
            category='security_settings',
            key='api_docs_enabled',
            value=value,
            description='是否公开 Swagger/OpenAPI 接口文档',
        ))
    db.session.commit()
    return jsonify(flag=True, msg='API 文档已启用' if enabled else 'API 文档已关闭')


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


@admin_bp.route('/api/admin/membership/config-settings/activation', methods=['GET'])
@admin_bp.route('/api/admin/system_settings/activation', methods=['GET'])
@login_required
def api_get_activation_settings():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足')
    return jsonify(flag=True, data={
        'activation_code_enabled': is_activation_code_enabled(),
    })


@admin_bp.route('/api/admin/membership/config-settings/activation', methods=['POST'])
@admin_bp.route('/api/admin/system_settings/activation', methods=['POST'])
@login_required
def api_save_activation_settings():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足')
    data = request.get_json(silent=True) or {}
    enabled = bool(data.get('activation_code_enabled'))
    row = SystemConfig.query.filter_by(
        category='activation_settings',
        key='activation_code_enabled',
    ).first()
    if row:
        row.value = 'true' if enabled else 'false'
        row.update_date_time = datetime.now(timezone.utc)
    else:
        db.session.add(SystemConfig(
            category='activation_settings',
            key='activation_code_enabled',
            value='true' if enabled else 'false',
            description='是否启用设备激活码',
        ))
    db.session.commit()
    return jsonify(flag=True, msg='激活设置已保存')


# 修改时间：2026-06-01  修改原因：新增数据重置功能，支持管理员一键清空所有业务数据并保留管理员账号
@admin_bp.route('/data_reset')
@login_required
def data_reset_page():
    if not current_user.is_admin:
        flash('权限不足', 'danger')
        return redirect(url_for('admin.dashboard'))
    return render_template('data_reset.html')


@admin_bp.route('/api/admin/system_settings/data_reset', methods=['POST'])
@login_required
def api_data_reset():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足')

    data = request.get_json(silent=True) or {}
    confirm = (data.get('confirm') or '').strip()
    if confirm not in ('确认重置', 'CONFIRM RESET'):
        return jsonify(flag=False, msg='确认文字不正确，操作已取消')

    # Find the admin user to preserve their id
    admin_user = User.query.filter_by(login_name='admin', is_deleted=False).first()
    preserve_user_ids = {admin_user.id} if admin_user else set()

    from models.device import (
        Device, DeviceBinding, DeviceStreamMeta,
        DeviceShareInvitation, BillingOrder, ActivationCode,
    )
    from models.measurement import MeasurementReport, MonitorMeasurementSession
    from storage.sqlite_session_store import get_session_data_store
    from models.data import (
        DataCollectionRecord, DataCollectionPacket,
        RawDataCollectionRecord, RawDataCollectionPacket,
        DataInspectionRecord, DataInspectionPoint, DataInspectionPacket,
    )
    from models.membership import (
        MembershipRecord, ActivationCard, UserMembership, DeviceMembership,
    )
    from models.log import (
        ErrorLog, LoginLog, PageView, SyncLog,
        VerificationCode, CardActivationAttempt, PaymentNotifyEvent,
        PaymentNotifyIpBlock,
    )

    detail = {}

    def _delete_all(model, label):
        count = db.session.query(model).delete(synchronize_session=False)
        detail[label] = count

    try:
        # ── 1. 业务数据 ─────────────────────────────────────────────
        _delete_all(DataInspectionPacket, '巡检数据包')
        _delete_all(DataInspectionPoint, '巡检巡检点')
        _delete_all(DataInspectionRecord, '巡检记录')
        _delete_all(DataCollectionPacket, '采集数据包')
        _delete_all(DataCollectionRecord, '采集记录')
        _delete_all(RawDataCollectionPacket, '原始采集数据包')
        _delete_all(RawDataCollectionRecord, '原始采集记录')
        session_ids = [
            row[0]
            for row in MonitorMeasurementSession.query.with_entities(
                MonitorMeasurementSession.id
            ).all()
        ]
        for session_id in session_ids:
            get_session_data_store().discard(session_id)
        _delete_all(MeasurementReport, '测量报告元数据')

        # ── 2. 设备相关 ──────────────────────────────────────────────
        _delete_all(MonitorMeasurementSession, '测量会话')
        _delete_all(MembershipRecord, '会员激活记录')
        _delete_all(UserMembership, '用户会员状态')
        _delete_all(DeviceMembership, '设备会员状态')
        _delete_all(ActivationCard, '激活卡')
        _delete_all(ActivationCode, '激活码')
        _delete_all(BillingOrder, '账单订单')
        _delete_all(DeviceShareInvitation, '设备共享邀请')
        _delete_all(DeviceStreamMeta, '设备流元数据')
        _delete_all(DeviceBinding, '设备绑定')
        _delete_all(Device, '设备')

        # ── 3. 会员 / 激活 / 账单 ────────────────────────────────────
        # 会员/激活/账单数据已在删除设备前清理，避免设备/用户外键约束导致重置失败。

        # ── 4. 日志 ──────────────────────────────────────────────────
        _delete_all(PaymentNotifyIpBlock, '支付风控封禁记录')
        _delete_all(PaymentNotifyEvent, '支付回调事件')
        _delete_all(CardActivationAttempt, '卡密激活尝试记录')
        _delete_all(VerificationCode, '邮箱验证码')
        _delete_all(SyncLog, '同步日志')
        _delete_all(LoginLog, '登录日志')
        _delete_all(PageView, '页面访问日志')
        _delete_all(ErrorLog, '错误日志')

        # ── 5. 非管理员用户 ──────────────────────────────────────────
        # 先删除非管理员 UserRole，再删除非管理员 User
        if preserve_user_ids:
            del_roles = db.session.query(UserRole).filter(
                UserRole.user_id.notin_(preserve_user_ids)
            ).delete(synchronize_session=False)
            del_users = db.session.query(User).filter(
                User.id.notin_(preserve_user_ids)
            ).delete(synchronize_session=False)
        else:
            del_roles = db.session.query(UserRole).delete(synchronize_session=False)
            del_users = db.session.query(User).delete(synchronize_session=False)
        detail['普通用户角色绑定'] = del_roles
        detail['普通用户账号'] = del_users

        db.session.commit()
        return jsonify(flag=True, msg='数据重置成功，所有业务数据已清空，管理员账号已保留。', detail=detail)

    except Exception as e:
        db.session.rollback()
        return jsonify(flag=False, msg=f'重置失败: {str(e)}')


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
                existing.is_published = False
                existing.published_at = None
                existing.published_by_user_id = None
                existing.update_date_time = datetime.now(timezone.utc)
            else:
                obj = model_cls(code=code, name=name, version=version,
                                file_md5=file_md5, file_name=f.filename, file_path=save_name,
                                is_published=False)
                db.session.add(obj)

            db.session.commit()
            results.append({'file': f.filename, 'success': True, 'msg': '上传成功'})
        except json.JSONDecodeError:
            results.append({'file': f.filename, 'success': False, 'msg': '文件不是有效的JSON格式'})
        except Exception as e:
            results.append({'file': f.filename, 'success': False, 'msg': str(e)})

    all_ok = all(r['success'] for r in results)
    return jsonify(flag=all_ok, msg='上传完成', results=results)


def _publish_config_item(model_cls, uid):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Admin permission required'), 403
    obj = model_cls.query.filter_by(uid=uid, is_deleted=False).first()
    if not obj:
        return jsonify(flag=False, msg='File not found'), 404
    obj.is_published = True
    obj.published_at = datetime.now(timezone.utc)
    obj.published_by_user_id = current_user.id
    obj.update_date_time = obj.published_at
    db.session.commit()
    return jsonify(flag=True, msg='Published')


def _download_config_file(obj):
    upload_dir = current_app.config['UPLOAD_DIR']
    file_path = os.path.join(upload_dir, obj.file_path)
    if not os.path.isfile(file_path):
        return jsonify(flag=False, msg='文件不存在'), 404
    return send_file(file_path, as_attachment=True, download_name=obj.file_name)


# 修改时间：2026-06-02  修改原因：新增上传频率限制配置页面及API接口（全局+用户级）

# ─── Rate Limit Config ──────────────────────────────────────────────────────

@admin_bp.route('/rate_limit_config')
@login_required
def rate_limit_config_page():
    if not current_user.is_admin:
        flash('权限不足', 'danger')
        return redirect(url_for('admin.dashboard'))
    return render_template('rate_limit_config.html')


@admin_bp.route('/api/admin/rate_limit_config', methods=['GET'])
@login_required
def api_rate_limit_get():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    global_ms = _get_global_rate_limit_ms()

    # 用户级覆盖
    per_user_rows = SystemConfig.query.filter(
        SystemConfig.category == 'upload_rate_limit',
        SystemConfig.key.like('user_%_ms')
    ).order_by(SystemConfig.id.desc()).all()
    user_overrides = []
    for row in per_user_rows:
        # key 格式: user_{id}_ms
        parts = row.key.split('_')
        if len(parts) == 3:
            try:
                uid = int(parts[1])
                u = User.query.filter_by(id=uid, is_deleted=False).first()
                if not u:
                    continue
                user_overrides.append(_serialize_rate_limit_user(u, row, global_ms))
            except (ValueError, IndexError):
                pass

    return jsonify(flag=True, globalMs=global_ms, userOverrides=user_overrides)


@admin_bp.route('/api/admin/rate_limit_config/users/search', methods=['GET'])
@login_required
def api_rate_limit_user_search():
    # 修改时间：2026-07-08  修改原因：频率限制用户级覆盖改为按账号搜索后点击设置，避免在页面默认铺开所有账号。
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    keyword = (request.args.get('keyword') or '').strip()
    if not keyword:
        return jsonify(flag=True, data=[])
    like = f'%{keyword}%'
    users = (
        User.query
        .filter(User.is_deleted == False)
        .filter((User.login_name.like(like)) | (User.real_name.like(like)))
        .order_by(User.id.asc())
        .limit(10)
        .all()
    )
    global_ms = _get_global_rate_limit_ms()
    return jsonify(flag=True, data=[_serialize_rate_limit_user(user, global_ms=global_ms) for user in users])


@admin_bp.route('/api/admin/rate_limit_config/user/<int:user_id>', methods=['GET'])
@login_required
def api_rate_limit_get_user(user_id):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    user = User.query.filter_by(id=user_id, is_deleted=False).first_or_404()
    return jsonify(flag=True, data=_serialize_rate_limit_user(user))


@admin_bp.route('/api/admin/rate_limit_config/global', methods=['POST'])
@login_required
def api_rate_limit_set_global():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    from models.config import SystemConfig
    from upload_rate_limit import clear_config_cache
    data = request.get_json(silent=True) or {}
    try:
        limit_ms = max(0, int(data.get('limitMs', 0)))
    except (TypeError, ValueError):
        return jsonify(flag=False, msg='limitMs 必须为整数'), 400

    cfg = SystemConfig.query.filter_by(
        category='upload_rate_limit', key='global_ms'
    ).first()
    if cfg:
        cfg.value = str(limit_ms)
    else:
        cfg = SystemConfig(category='upload_rate_limit', key='global_ms', value=str(limit_ms),
                           description='全局上传最小间隔(ms)，0=不限制')
        db.session.add(cfg)
    db.session.commit()
    clear_config_cache()
    return jsonify(flag=True, msg=f'全局限制已设为 {limit_ms} ms', limitMs=limit_ms)


@admin_bp.route('/api/admin/rate_limit_config/user', methods=['POST'])
@login_required
def api_rate_limit_set_user():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    from models.config import SystemConfig
    from upload_rate_limit import clear_config_cache
    data = request.get_json(silent=True) or {}
    try:
        target_uid = int(data.get('userId', 0))
        limit_ms = max(0, int(data.get('limitMs', 0)))
    except (TypeError, ValueError):
        return jsonify(flag=False, msg='参数错误'), 400

    target_user = User.query.filter_by(id=target_uid, is_deleted=False).first()
    if not target_user:
        return jsonify(flag=False, msg='用户不存在'), 404

    key = f'user_{target_uid}_ms'
    cfg = SystemConfig.query.filter_by(category='upload_rate_limit', key=key).first()
    if cfg:
        cfg.value = str(limit_ms)
    else:
        cfg = SystemConfig(category='upload_rate_limit', key=key, value=str(limit_ms),
                           description=f'用户 {target_user.login_name} 的上传最小间隔(ms)')
        db.session.add(cfg)
    db.session.commit()
    clear_config_cache()
    return jsonify(flag=True, msg=f'用户 {target_user.login_name} 限制已设为 {limit_ms} ms')


@admin_bp.route('/api/admin/rate_limit_config/user/<int:user_id>', methods=['DELETE'])
@login_required
def api_rate_limit_delete_user(user_id):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    from models.config import SystemConfig
    from upload_rate_limit import clear_config_cache
    key = f'user_{user_id}_ms'
    cfg = SystemConfig.query.filter_by(category='upload_rate_limit', key=key).first()
    if cfg:
        db.session.delete(cfg)
        db.session.commit()
    clear_config_cache()
    return jsonify(flag=True, msg='用户覆盖配置已删除')


# 修改时间：2026-06-16  修改原因：新增程序调试→接收调试页面，接收硬件DTU(银尔达)发送的LT协议帧数据
# ─── Debug Receiver (程序调试 - 接收调试) ───────────────────────────

@admin_bp.route('/debug_receiver')
@login_required
def debug_receiver_page():
    """接收调试页面 — 实时展示硬件设备通过 HTTP 发送的 LT 协议帧数据。
    硬件端只需将 URL 改为 /api/debugReceiver/upload 即可接入。
    """
    return render_template('debug_receiver.html')


# 修改时间：2026-05-28  修改原因：新增数据看板页面，集成到管理后台，支持实时SSE推送

# ─── Monitor Board (用户数据 - 数据看板) ──────────────────────────

@admin_bp.route('/monitor_board')
@login_required
def monitor_board_page():
    # 修改时间：2026-06-01  修改原因：支持 WPF 内嵌模式，只显示监听数据主体区域
    embed_mode = request.args.get('embed', '0').strip().lower() in ('1', 'true', 'yes')
    return render_template('monitor_board.html', embed_mode=embed_mode)


@admin_bp.route('/connected_devices')
@login_required
def connected_devices_page():
    """管理员手动查询当前仍在进行中的设备测试。"""
    return render_template('connected_devices.html')


@admin_bp.route('/api/admin/connected_devices', methods=['GET'])
@login_required
def api_connected_devices():
    from storage.session_management_cache import session_management_cache

    page = max(1, request.args.get('page', 1, type=int) or 1)
    per_page = min(max(1, request.args.get('per_page', 20, type=int) or 20), 100)
    user_id = request.args.get('user_id', type=int)
    sort_by = (request.args.get('sort_by') or 'packet_count').strip().lower()
    sort_order = (request.args.get('sort_order') or 'desc').strip().lower()
    if sort_by not in ('packet_count', 'duration'):
        sort_by = 'packet_count'
    if sort_order not in ('asc', 'desc'):
        sort_order = 'desc'

    # 账号归属以设备 owner 绑定为准，而不是“谁点击了开始测试”。管理员代用户
    # 开始测试时，两者可能并不相同。
    query = (
        db.session.query(MonitorMeasurementSession, Device, DeviceBinding, User)
        .join(Device, MonitorMeasurementSession.device_id == Device.id)
        .outerjoin(
            DeviceBinding,
            and_(
                DeviceBinding.device_id == Device.id,
                DeviceBinding.is_owner == True,
                DeviceBinding.is_deleted == False,
            ),
        )
        .outerjoin(User, DeviceBinding.user_id == User.id)
        .filter(
            MonitorMeasurementSession.status.in_(('running', 'paused')),
            MonitorMeasurementSession.is_deleted == False,
            Device.is_deleted == False,
        )
    )
    if user_id:
        query = query.filter(DeviceBinding.user_id == user_id)

    now = datetime.now(timezone.utc)
    items = []
    for measurement, device, owner_binding, owner in query.all():
        try:
            management = session_management_cache.get(measurement.id) or {}
        except Exception:
            management = {}
        accepted = max(
            int(management.get('record_count') or 0),
            int(measurement.record_count or 0),
        )
        rejected = int(management.get('rejected_count') or 0)
        failed = int(management.get('failed_count') or 0)
        abnormal = int(management.get('abnormal_count') or 0)
        received = max(
            int(management.get('received_count') or 0),
            accepted + rejected + failed + abnormal,
        )
        started_at = measurement.started_at
        if started_at and started_at.tzinfo is None:
            started_at_utc = started_at.replace(tzinfo=timezone.utc)
        else:
            started_at_utc = started_at.astimezone(timezone.utc) if started_at else now
        duration_seconds = max(0, int((now - started_at_utc).total_seconds()))
        items.append({
            'sessionId': measurement.id,
            'deviceId': device.id,
            'deviceName': device.name,
            'businessDeviceId': device.business_device_id,
            'userId': owner.id if owner else measurement.user_id,
            'userCode': owner.display_login_name if owner else '',
            'userName': (owner.real_name or owner.display_login_name) if owner else '',
            'status': measurement.status,
            'receivedCount': received,
            'acceptedCount': accepted,
            'rejectedCount': rejected,
            'failedCount': failed,
            'abnormalCount': abnormal,
            'startedAt': started_at_utc.isoformat() if started_at else None,
            'durationSeconds': duration_seconds,
        })

    sort_key = 'receivedCount' if sort_by == 'packet_count' else 'durationSeconds'
    items.sort(
        key=lambda item: (item[sort_key], item['sessionId']),
        reverse=sort_order == 'desc',
    )
    total = len(items)
    pages = (total + per_page - 1) // per_page if total else 0
    if pages and page > pages:
        page = pages
    start = (page - 1) * per_page
    return jsonify(
        flag=True,
        data=items[start:start + per_page],
        total=total,
        pages=pages,
        page=page,
        per_page=per_page,
        queriedAt=now.isoformat(),
    )


# 修改时间：2026-06-11  修改原因：数据看板使用3秒短缓存与批量查询，避免多个页签高频刷新压垮数据库
def _build_monitor_payload(user_id: int, is_admin: bool) -> dict:
    from models.device import Device, DeviceBinding, DeviceStreamMeta
    from models.measurement import MonitorMeasurementSession
    from dashboard.measurement_session import get_open_session, serialize_session
    from storage.measurement_records import read_measurement_items
    from storage.sqlite_session_store import get_session_data_store

    db.session.expire_all()
    now = datetime.now(timezone.utc)
    cache_key = ('admin', 0) if is_admin else ('user', int(user_id))
    revision = get_admin_revision() if is_admin else get_user_revision(user_id)
    now_mono = time.monotonic()
    with _monitor_snapshot_cache_lock:
        cached = _monitor_snapshot_cache.get(cache_key)
        if cached:
            age = now_mono - cached['created_mono']
            if age < _MONITOR_SNAPSHOT_CACHE_TTL_SEC and cached['revision'] == revision:
                payload = dict(cached['payload'])
                payload['serverTime'] = now.isoformat()
                return payload

    query = (
        db.session.query(DeviceBinding, Device, User)
        .join(Device, DeviceBinding.device_id == Device.id)
        .join(User, DeviceBinding.user_id == User.id)
        .filter(DeviceBinding.is_deleted == False)
        .filter(Device.is_deleted == False)
        .filter(User.is_deleted == False)
    )
    if is_admin:
        rows = query.all()
    else:
        rows = query.filter(DeviceBinding.user_id == user_id).all()

    device_ids = [device.id for _binding, device, _user in rows]
    stream_meta_by_device = {}
    latest_measurement_by_device = {}
    if device_ids:
        stream_meta_by_device = {
            meta.device_id: meta
            for meta in DeviceStreamMeta.query
            .filter(DeviceStreamMeta.device_id.in_(device_ids), DeviceStreamMeta.is_deleted == False)
            .all()
        }
        latest_sessions = (
            MonitorMeasurementSession.query.filter(
                MonitorMeasurementSession.device_id.in_(device_ids),
                MonitorMeasurementSession.is_deleted == False,
            )
            .order_by(
                MonitorMeasurementSession.device_id.asc(),
                MonitorMeasurementSession.id.desc(),
            )
            .all()
        )
        seen_devices = set()
        store = get_session_data_store()
        for latest_session in latest_sessions:
            if latest_session.device_id in seen_devices:
                continue
            seen_devices.add(latest_session.device_id)
            if not store.has_session(latest_session.id):
                continue
            _first, last_seq = store.get_stream_range(
                latest_session.id,
                latest_session.device_id,
            )
            items, _has_more = read_measurement_items(
                latest_session.id,
                latest_session.device_id,
                after_seq=max(0, int(last_seq or 1) - 1),
                limit=1,
            )
            if items:
                latest_measurement_by_device[latest_session.device_id] = items[-1]

    code_enabled = is_activation_code_enabled()
    devices_data = []
    for binding, device, user in rows:
        stream_meta = stream_meta_by_device.get(device.id)
        latest_measurement = latest_measurement_by_device.get(device.id)
        show_value = (latest_measurement or {}).get('ShowValue')
        last_data_time = stream_meta.last_data_time if stream_meta else None
        if last_data_time and last_data_time.tzinfo is None:
            last_data_time = last_data_time.replace(tzinfo=timezone.utc)
        latest_measurement_time = _parse_monitor_live_time(
            (latest_measurement or {}).get('TimeIso')
        )
        if latest_measurement_time and (not last_data_time or latest_measurement_time > last_data_time):
            last_data_time = latest_measurement_time

        live_session = get_live_session(device.id)
        live_latest = latest_live_packet(live_session) if live_session else None
        live_payload = serialize_live_session(live_session) if live_session else None
        open_session = get_open_session(device.id)
        if live_payload and open_session and open_session.uid == live_session.get('ReportId'):
            live_payload['SessionId'] = open_session.id
            live_payload['Status'] = open_session.status
            live_payload['PausedAt'] = open_session.paused_at.isoformat() if open_session.paused_at else live_payload.get('PausedAt')
            live_payload['EndedAt'] = open_session.ended_at.isoformat() if open_session.ended_at else live_payload.get('EndedAt')
        if live_session:
            show_value = (live_latest or {}).get('ShowValue') if live_latest else show_value
            live_time = _parse_monitor_live_time(
                (live_latest or {}).get('TimeIso') if live_latest else live_session.get('UpdatedAt')
            )
            if live_time and (not last_data_time or live_time > last_data_time):
                last_data_time = live_time
        is_online = bool(last_data_time and (now - last_data_time).total_seconds() < 60)

        user_info = None
        if is_admin:
            user_info = {'loginName': user.login_name, 'realName': user.real_name or user.login_name}
        membership = get_device_membership(device.id)
        activation = membership_status_payload(membership)
        activation['ActivationCodeEnabled'] = code_enabled

        devices_data.append({
            'deviceId': device.id,
            'bindingId': binding.id,
            'businessDeviceId': device.business_device_id,
            'name': device.name,
            'hardwareId': device.hardware_id or '',
            'sourceType': device.source_type,
            'isOnline': is_online,
            'lastDataTime': last_data_time.isoformat() if last_data_time else None,
            'showValue': show_value,
            'totalPackets': int(live_payload['PacketCount'] or 0) if live_payload else (stream_meta.total_packets if stream_meta else 0),
            'bindTime': binding.create_date_time.isoformat() if binding.create_date_time else None,
            'boundUser': user_info,
            'isOwner': bool(binding.is_owner),
            'canMeasure': bool(binding.can_measure),
            'activation': activation,
            'activeMeasurement': live_payload or serialize_session(open_session),
        })

    payload = {
        'devices': devices_data,
        'serverTime': now.isoformat(),
        'isAdmin': is_admin,
    }
    with _monitor_snapshot_cache_lock:
        _monitor_snapshot_cache[cache_key] = {
            'created_mono': now_mono,
            'revision': revision,
            'payload': payload,
        }
    return payload


def _parse_monitor_live_time(value):
    if not value:
        return None
    try:
        dt = datetime.fromisoformat(str(value).replace('Z', '+00:00'))
    except ValueError:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


@admin_bp.route('/api/admin/monitor_snapshot')
@login_required
def api_monitor_snapshot():
    # 修改时间：2026-06-01  修改原因：新增数据看板快照接口，页面聚焦时立即补拉最新数据
    payload = _build_monitor_payload(current_user.id, current_user.is_admin)
    return jsonify(flag=True, data=payload)


def _admin_device_access(device_id: int):
    from models.device import Device, DeviceBinding

    device = Device.query.filter_by(id=device_id, is_deleted=False).first()
    if not device:
        return None, None
    if current_user.is_admin:
        return device, None
    binding = DeviceBinding.query.filter_by(
        device_id=device_id,
        user_id=current_user.id,
        is_deleted=False,
    ).first()
    if not binding:
        return None, None
    return device, binding


@admin_bp.route('/api/admin/monitor_measurement/start', methods=['POST'])
@login_required
def api_admin_measurement_start():
    from dashboard.measurement_session import get_open_session, serialize_session
    from membership.service import get_device_membership
    from models.device import DeviceStreamMeta
    from models.measurement import MonitorMeasurementSession

    data = request.get_json(silent=True) or {}
    device_id = data.get('DeviceId') or data.get('deviceId')
    device, binding = _admin_device_access(int(device_id or 0))
    if not device:
        return jsonify(flag=False, msg='设备不存在或无权限'), 403
    if binding and not binding.can_measure:
        return jsonify(flag=False, msg='无测量权限'), 403
    if device.source_type != 'relay':
        return jsonify(flag=False, msg='本地连接同步设备只能在本地连接页签进行测量'), 400
    membership = get_device_membership(device.id)
    if not current_user.is_admin and (not membership or not membership.is_active):
        return jsonify(flag=False, msg='请先执行激活操作'), 400
    open_session = get_open_session(device.id)
    now = datetime.now(timezone.utc)
    if open_session:
        if open_session.status == 'ended':
            return jsonify(flag=False, msg='上一次测量已结束，请先保存或放弃'), 400
        open_session.status = 'running'
        open_session.paused_at = None
        open_session.update_date_time = now
        db.session.commit()
        _invalidate_monitor_snapshot_cache()
        return jsonify(flag=True, data=serialize_session(open_session))
    stream_meta = DeviceStreamMeta.query.filter_by(device_id=device.id, is_deleted=False).first()
    if not stream_meta:
        stream_meta = DeviceStreamMeta(
            device_id=device.id,
            stream_id=f"stream-{uuid.uuid4().hex[:24]}",
            total_packets=0,
        )
        db.session.add(stream_meta)
    stream_meta.total_packets = 0
    stream_meta.update_date_time = now
    session = MonitorMeasurementSession(
        device_id=device.id,
        user_id=current_user.id,
        source_type='relay',
        status='running',
        started_at=now,
    )
    db.session.add(session)
    # 网页端与客户端必须使用同一套持久化语义：启动成功前先创建会话
    # SQLite，目录月份固定为首次创建时间，跨月保存时不迁移。
    db.session.flush()
    from storage.sqlite_session_store import get_session_data_store
    store = get_session_data_store()
    try:
        store.ensure_session(session.id, {
            'session_id': session.id,
            'test_name': '',
            'start_time_ms': int(now.timestamp() * 1000),
            'created_at': now.isoformat(),
            'status': 'RUNNING',
        })
        db.session.commit()
    except Exception:
        current_app.logger.exception(
            'Failed to initialize admin measurement SQLite session_id=%s', session.id
        )
        store.discard(session.id)
        db.session.rollback()
        return jsonify(flag=False, msg='报告数据库创建失败，请稍后重试'), 503
    _invalidate_monitor_snapshot_cache()
    return jsonify(flag=True, data=serialize_session(session))


@admin_bp.route('/api/admin/monitor_measurement/<action>', methods=['POST'])
@login_required
def api_admin_measurement_action(action):
    from dashboard.measurement_session import serialize_report, serialize_session
    from models.measurement import MonitorMeasurementSession
    from storage.report_service import seal_session_report, serialize_manifest
    from storage.sqlite_session_store import get_session_data_store

    if action not in ('pause', 'resume', 'finish', 'save', 'discard'):
        return jsonify(flag=False, msg='不支持的操作'), 400
    data = request.get_json(silent=True) or {}
    session_id = int(data.get('SessionId') or data.get('sessionId') or 0)
    session = MonitorMeasurementSession.query.filter_by(id=session_id, is_deleted=False).first()
    if not session:
        return jsonify(flag=False, msg='会话不存在'), 404
    device, binding = _admin_device_access(session.device_id)
    if not device:
        return jsonify(flag=False, msg='无权限'), 403
    if binding and not binding.can_measure:
        return jsonify(flag=False, msg='无测量权限'), 403
    now = datetime.now(timezone.utc)
    if action == 'pause':
        if session.status != 'running':
            return jsonify(flag=False, msg='只有运行中的测量可以暂停'), 400
        session.status = 'paused'
        session.paused_at = now
    elif action == 'resume':
        if session.status != 'paused':
            return jsonify(flag=False, msg='只有暂停中的测量可以继续'), 400
        session.status = 'running'
        session.paused_at = None
    elif action == 'finish':
        if session.status not in ('running', 'paused'):
            return jsonify(flag=False, msg='当前测量不能结束'), 400
        store = get_session_data_store()
        durable_count = store.record_count(session.id)
        if durable_count > 0 and durable_count != int(session.record_count or 0):
            session.record_count = durable_count
        if durable_count <= 0:
            session.status = 'discarded'
            session.ended_at = now
            session.is_deleted = True
            session.update_date_time = now
            store.discard(session.id)
            db.session.commit()
            _invalidate_monitor_snapshot_cache()
            return jsonify(flag=True, msg='当前没有数据，不生产报告', data={
                'SessionId': session.id,
                'Status': 'discarded',
                'PacketCount': 0,
                'NoData': True,
            })
        session.status = 'ended'
        session.ended_at = now
    elif action == 'save':
        report_name = (data.get('ReportName') or data.get('reportName') or '').strip()
        if not report_name:
            return jsonify(flag=False, msg='请输入报告名称'), 400
        store = get_session_data_store()
        durable_count = store.record_count(session.id)
        if durable_count > 0 and durable_count != int(session.record_count or 0):
            session.record_count = durable_count
        if durable_count <= 0:
            session.status = 'discarded'
            session.is_deleted = True
            session.ended_at = now
            session.update_date_time = now
            store.discard(session.id)
            db.session.commit()
            _invalidate_monitor_snapshot_cache()
            return jsonify(flag=False, msg='当前没有数据，不生产报告'), 400
        if session.status in ('running', 'paused'):
            session.ended_at = now
        session.status = 'ended'
        session.report_name = report_name[:120]
        session.report_status = 'COMPLETING'
        session.update_date_time = now
        db.session.commit()
        try:
            report = seal_session_report(session)
        except Exception:
            current_app.logger.exception('Admin report seal failed session_id=%s', session.id)
            return jsonify(flag=False, msg='报告封存失败，活动数据已保留'), 503
        _invalidate_monitor_snapshot_cache()
        payload = serialize_report(session)
        payload['Manifest'] = serialize_manifest(report)
        return jsonify(flag=True, data=payload)
    elif action == 'discard':
        get_session_data_store().discard(session.id)
        session.status = 'discarded'
        session.is_deleted = True
    session.update_date_time = now
    db.session.commit()
    _invalidate_monitor_snapshot_cache()
    return jsonify(flag=True, data=serialize_session(session))


@admin_bp.route('/api/admin/monitor_reports/<int:device_id>', methods=['GET'])
@login_required
def api_admin_monitor_reports(device_id):
    from dashboard.measurement_session import serialize_report
    from models.measurement import MonitorMeasurementSession

    device, _binding = _admin_device_access(device_id)
    if not device:
        return jsonify(flag=False, msg='设备不存在或无权限'), 403
    rows = MonitorMeasurementSession.query.filter_by(
        device_id=device_id,
        status='saved',
        is_deleted=False,
    ).order_by(MonitorMeasurementSession.saved_at.desc(), MonitorMeasurementSession.id.desc()).all()
    return jsonify(flag=True, data=[serialize_report(row) for row in rows])


@admin_bp.route('/api/admin/monitor_session_detail/<int:session_id>', methods=['GET'])
@login_required
def api_admin_monitor_session_detail(session_id):
    from dashboard.measurement_session import build_session_detail
    from models.measurement import MonitorMeasurementSession

    session = MonitorMeasurementSession.query.filter_by(id=session_id, is_deleted=False).first()
    if not session:
        return jsonify(flag=False, msg='测量不存在'), 404
    device, _binding = _admin_device_access(session.device_id)
    if not device:
        return jsonify(flag=False, msg='无权限'), 403
    live_session = get_live_session(device.id)
    if live_session and live_session.get('ReportId') == session.uid:
        detail = serialize_live_session(live_session)
        return jsonify(flag=True, **{
            'report': {
                'SessionId': session.id,
                'SessionUid': session.uid,
                'IsLive': True,
                'DeviceId': device.id,
                'UserId': session.user_id,
                'SourceType': session.source_type,
                'ReportName': session.report_name or detail.get('ReportName') or '',
                'Status': session.status,
                'StartedAt': detail.get('StartedAt'),
                'PausedAt': session.paused_at.isoformat() if session.paused_at else detail.get('PausedAt'),
                'EndedAt': session.ended_at.isoformat() if session.ended_at else detail.get('EndedAt'),
                'SavedAt': None,
                'PacketCount': detail.get('PacketCount') or 0,
                'MinValue': detail.get('MinValue'),
                'MaxValue': detail.get('MaxValue'),
                'AvgValue': detail.get('AvgValue'),
                'DecimalPlaces': detail.get('DecimalPlaces') or 0,
                'DeviceName': device.name,
                'HardwareId': device.hardware_id or '',
            },
            'data': detail.get('Data') or [],
            'chartPoints': detail.get('ChartPoints') or [],
            'total': detail.get('PacketCount') or 0,
            'deviceName': device.name,
            'hardwareId': device.hardware_id or '',
        })
    detail = build_session_detail(session)
    return jsonify(flag=True, **{
        'report': detail['Report'],
        'data': detail['Data'],
        'chartPoints': detail['ChartPoints'],
        'total': detail['Total'],
        'deviceName': detail['DeviceName'],
        'hardwareId': detail['HardwareId'],
    })


@admin_bp.route('/api/admin/monitor_report_export/<int:session_id>', methods=['GET'])
@login_required
def api_admin_monitor_report_export(session_id):
    import csv, io
    from flask import send_file
    from models.measurement import MonitorMeasurementSession
    from storage.measurement_records import read_measurement_items
    from storage.sqlite_session_store import get_session_data_store

    session = MonitorMeasurementSession.query.filter_by(id=session_id, status='saved', is_deleted=False).first()
    if not session:
        return jsonify(flag=False, msg='报告不存在'), 404
    device, _binding = _admin_device_access(session.device_id)
    if not device:
        return jsonify(flag=False, msg='无权限'), 403
    if not get_session_data_store().has_session(session_id):
        return jsonify(flag=False, msg='报告文件不存在'), 404
    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(['序号', '报告名称', '设备名称', '硬件ID', '时间', '数值', '原始值', '设备码', '单位码'])
    idx = 1
    after_seq = 0
    while True:
        items, has_more = read_measurement_items(
            session_id,
            device.id,
            after_seq=after_seq,
            limit=5000,
        )
        if not items:
            break
        for item in items:
            writer.writerow([
                idx, session.report_name or '', device.name, device.hardware_id or '',
                item.get('Time'), item.get('ShowValue'), item.get('Value'),
                item.get('DeviceCode'), item.get('UnitCode'),
            ])
            idx += 1
        after_seq = int(items[-1].get('Seq') or after_seq)
        if not has_more:
            break
    output.seek(0)
    buf = io.BytesIO(output.getvalue().encode('utf-8-sig'))
    safe_name = (session.report_name or device.name or 'report').replace('/', '_').replace('\\', '_')
    return send_file(buf, mimetype='text/csv', as_attachment=True, download_name=f'{safe_name}.csv')


@admin_bp.route('/api/admin/monitor_stream')
@login_required
def api_monitor_stream():
    import json as _json
    from flask import Response, stream_with_context

    user_id = current_user.id
    is_admin = current_user.is_admin

    @stream_with_context
    def gen():
        # 修改时间：2026-06-01  修改原因：SSE 改为事件驱动等待通知，降低空闲轮询带来的数据库开销
        last_revision = get_admin_revision()
        payload = _build_monitor_payload(user_id, is_admin)
        yield f"data: {_json.dumps(payload, ensure_ascii=False)}\n\n"
        while True:
            try:
                new_revision = wait_for_admin_update(last_revision, timeout_sec=25.0)
                if new_revision == last_revision:
                    yield ": ping\n\n"
                    continue
                last_revision = new_revision
                payload = _build_monitor_payload(user_id, is_admin)
                yield f"data: {_json.dumps(payload, ensure_ascii=False)}\n\n"
            except Exception:
                yield ": retry\n\n"

    return Response(
        gen(),
        mimetype='text/event-stream',
        headers={
            'Cache-Control': 'no-cache',
            'X-Accel-Buffering': 'no',
            'Connection': 'keep-alive',
        }
    )


# ─── Admin Device Binding Management ─────────────────────────────
# 修改时间：2026-05-28  修改原因：新增管理员设备绑定管理：查看汇总、解绑、迁移

@admin_bp.route('/device_bindings')
@login_required
def device_bindings_page():
    # 修改时间：2026-06-12  修改原因：设备管理页面已合并到数据看板，旧地址保留为兼容跳转
    embed_mode = request.args.get('embed', '0').strip().lower() in ('1', 'true', 'yes')
    if embed_mode:
        return redirect(url_for('admin.monitor_board_page', embed=1))
    return redirect(url_for('admin.monitor_board_page'))


@admin_bp.route('/api/admin/membership/my_device_statuses', methods=['GET'])
@login_required
def api_admin_my_device_statuses():
    from models.device import DeviceBinding

    bindings = DeviceBinding.query.filter_by(
        user_id=current_user.id, is_deleted=False, is_owner=True
    ).all()
    code_enabled = is_activation_code_enabled()
    items = []
    for binding in bindings:
        if not binding.device or binding.device.is_deleted:
            continue
        device = binding.device
        membership = get_device_membership(device.id)
        payload = membership_status_payload(membership)
        payload['BusinessDeviceId'] = device.business_device_id
        payload['DeviceName'] = device.name
        payload['HardwareId'] = device.hardware_id
        payload['ActivationCodeEnabled'] = code_enabled
        items.append(payload)
    return jsonify(flag=True, data=items)


@admin_bp.route('/api/admin/membership/activate_device', methods=['POST'])
@login_required
def api_admin_activate_device():
    data = request.get_json(silent=True) or {}
    business_device_id = (data.get('business_device_id') or '').strip()
    card_code = (data.get('card_code') or '').strip()

    if not business_device_id:
        return jsonify(flag=False, msg='请选择要激活的设备')

    device, err = resolve_device_for_user(current_user.id, business_device_id)
    if err:
        return jsonify(flag=False, msg=err)

    code_enabled = is_activation_code_enabled()
    membership = get_device_membership(device.id)

    if code_enabled:
        if not card_code:
            status = membership_status_payload(membership)
            return jsonify(
                flag=False,
                msg='请输入激活码',
                expire_at=status.get('ExpireAt'),
                days_remaining=status.get('DaysRemaining', 0),
            )
        card, membership, record, consume_err = consume_activation_card_for_device(
            card_code=card_code,
            user_id=current_user.id,
            device_id=device.id,
            note=f'Card category: {card.category.name if card and card.category else ""}',
        )
        if consume_err:
            return jsonify(flag=False, msg=consume_err)
    else:
        allowed, reason = can_apply_free_activation(membership)
        if not allowed:
            return jsonify(flag=False, msg=reason)
        if card_code:
            return jsonify(flag=False, msg='当前未启用激活码，不需要输入激活码')
        membership, record = extend_device_membership(
            device_id=device.id,
            user_id=current_user.id,
            duration_days=FREE_ACTIVATION_DAYS,
            activation_type='free_grant',
            note='Free activation via monitor board',
        )

    db.session.commit()
    _invalidate_monitor_snapshot_cache()
    expire_at = membership.expire_at
    if expire_at and expire_at.tzinfo is None:
        expire_at = expire_at.replace(tzinfo=timezone.utc)
    return jsonify(
        flag=True,
        msg='设备激活成功',
        data={
            'business_device_id': device.business_device_id,
            'device_name': device.name,
            'duration_days': record.duration_days,
            'expire_at': expire_at.strftime('%Y-%m-%dT%H:%M:%SZ') if expire_at else None,
        },
    )


@admin_bp.route('/device/<int:device_id>')
@login_required
def device_detail_page(device_id):
    # 修改时间：2026-05-28  修改原因：新增设备详情独立页面，支持完整的历史数据查看
    from models.device import Device, DeviceBinding
    # 修改时间：2026-06-03  修改原因：支持 WPF 内嵌模式，仅显示主体内容区
    embed_mode = request.args.get('embed', '0').strip().lower() in ('1', 'true', 'yes')
    device = Device.query.filter_by(id=device_id, is_deleted=False).first_or_404()
    if not current_user.is_admin:
        binding = DeviceBinding.query.filter_by(
            device_id=device_id, user_id=current_user.id, is_deleted=False
        ).first()
        if not binding:
            flash('无权限访问该设备', 'danger')
            if embed_mode:
                return redirect(url_for('admin.monitor_board_page', embed=1))
            return redirect(url_for('admin.monitor_board_page'))
    # Find the binding for the unbind button (any active binding)
    # Also check ownership for share button
    owner_binding = DeviceBinding.query.filter_by(
        device_id=device_id, user_id=current_user.id, is_owner=True, is_deleted=False
    ).first()
    binding = DeviceBinding.query.filter_by(device_id=device_id, user_id=current_user.id, is_deleted=False).first()
    return render_template('device_detail.html', device=device, binding=binding,
                           is_owner=bool(owner_binding or current_user.is_admin),
                           embed_mode=embed_mode)


@admin_bp.route('/api/admin/device_bindings', methods=['GET'])
@login_required
def api_device_bindings():
    # 修改时间：2026-05-28  修改原因：普通用户也可以查看自己的设备，管理员看全部
    from models.device import Device, DeviceBinding, DeviceStreamMeta

    page = request.args.get('page', 1, type=int)
    per_page = request.args.get('per_page', 20, type=int)
    keyword = request.args.get('keyword', '').strip()

    query = (
        db.session.query(DeviceBinding, Device, User)
        .join(Device, DeviceBinding.device_id == Device.id)
        .join(User, DeviceBinding.user_id == User.id)
        .filter(DeviceBinding.is_deleted == False)
        .filter(Device.is_deleted == False)
        .filter(User.is_deleted == False)
    )
    if not current_user.is_admin:
        query = query.filter(DeviceBinding.user_id == current_user.id)
    if keyword:
        query = query.filter(
            db.or_(
                Device.hardware_id.contains(keyword),
                Device.name.contains(keyword),
                User.login_name.contains(keyword),
                User.real_name.contains(keyword),
            )
        )
    pagination = query.order_by(DeviceBinding.create_date_time.desc()).paginate(
        page=page, per_page=per_page, error_out=False
    )

    items = []
    for binding, device, user in pagination.items:
        stream = DeviceStreamMeta.query.filter_by(device_id=device.id, is_deleted=False).first()
        items.append({
            'bindingId': binding.id,
            'deviceId': device.id,
            'deviceName': device.name,
            'hardwareId': device.hardware_id or '',
            'businessDeviceId': device.business_device_id,
            'sourceType': device.source_type,
            'userId': user.id,
            'userLoginName': user.login_name,
            'userRealName': user.real_name or user.login_name,
            'bindTime': binding.create_date_time.strftime('%Y-%m-%d %H:%M') if binding.create_date_time else '',
            'totalPackets': stream.total_packets if stream else 0,
        })

    return jsonify(flag=True, data=items, total=pagination.total, pages=pagination.pages)


@admin_bp.route('/api/admin/device_bindings/<int:binding_id>/unbind', methods=['POST'])
@login_required
def api_device_binding_unbind(binding_id):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403
    from models.device import DeviceBinding

    binding = DeviceBinding.query.filter_by(id=binding_id, is_deleted=False).first()
    if not binding:
        return jsonify(flag=False, msg='绑定记录不存在')

    unbind_monitor_device_binding(binding, actor_is_admin=True)
    db.session.commit()
    _invalidate_monitor_snapshot_cache()
    return jsonify(flag=True, msg='设备已解绑，设备状态已重置')


@admin_bp.route('/api/admin/device_bindings/<int:binding_id>/migrate', methods=['POST'])
@login_required
def api_device_binding_migrate(binding_id):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足'), 403

    from models.device import Device, DeviceBinding, DeviceStreamMeta
    from models.measurement import MeasurementReport, MonitorMeasurementSession
    from storage.sqlite_session_store import get_session_data_store

    data = request.get_json(silent=True) or {}
    target_user_id = data.get('targetUserId')
    keep_data = bool(data.get('keepData', True))

    if not target_user_id:
        return jsonify(flag=False, msg='请指定目标用户')

    binding = DeviceBinding.query.filter_by(id=binding_id, is_deleted=False).first()
    if not binding:
        return jsonify(flag=False, msg='绑定记录不存在')

    target_user = User.query.filter_by(id=target_user_id, is_deleted=False).first()
    if not target_user:
        return jsonify(flag=False, msg='目标用户不存在')

    if binding.user_id == target_user_id:
        return jsonify(flag=False, msg='目标用户与当前绑定用户相同')

    # Check no existing active binding for target user on this device
    conflict = DeviceBinding.query.filter_by(
        device_id=binding.device_id, user_id=target_user_id, is_deleted=False
    ).first()
    if conflict:
        return jsonify(flag=False, msg='目标用户已绑定该设备')

    now_utc = datetime.now(timezone.utc)

    if not keep_data:
        sessions = MonitorMeasurementSession.query.filter_by(
            device_id=binding.device_id,
            is_deleted=False,
        ).all()
        session_ids = [session.id for session in sessions]
        for session_id in session_ids:
            get_session_data_store().discard(session_id)
        MeasurementReport.query.filter(
            MeasurementReport.session_id.in_(session_ids)
        ).update(
            {'is_deleted': True, 'update_date_time': now_utc},
            synchronize_session=False,
        )
        MonitorMeasurementSession.query.filter(
            MonitorMeasurementSession.id.in_(session_ids)
        ).update(
            {'is_deleted': True, 'update_date_time': now_utc},
            synchronize_session=False,
        )
        DeviceStreamMeta.query.filter_by(device_id=binding.device_id, is_deleted=False).update(
            {'total_packets': 0, 'last_data_time': None, 'first_data_time': None,
             'update_date_time': now_utc}, synchronize_session=False
        )

    # Reassign binding to target user
    binding.user_id = target_user_id
    binding.update_date_time = now_utc

    # Re-activate device if it was deactivated
    device = Device.query.get(binding.device_id)
    if device and not device.is_active:
        device.is_active = True
        device.update_date_time = now_utc

    db.session.commit()
    _invalidate_monitor_snapshot_cache()
    return jsonify(flag=True, msg=f'已成功迁移至账户 [{target_user.login_name}]')


# ─── Device Detail: History + Live Stream ─────────────────────────────────────
# 修改时间：2026-05-27  修改原因：新增设备历史数据查询、实时单设备流、CSV导出
@admin_bp.route('/api/admin/device_history/<int:device_id>', methods=['GET'])
@login_required
def api_device_history(device_id):
    from models.device import Device, DeviceBinding
    from models.measurement import MonitorMeasurementSession
    from storage.measurement_records import read_measurement_items
    from storage.sqlite_session_store import get_session_data_store

    device = Device.query.filter_by(id=device_id, is_deleted=False).first()
    if not device:
        return jsonify(flag=False, msg='设备不存在')
    if not current_user.is_admin:
        binding = DeviceBinding.query.filter_by(
            device_id=device_id,
            user_id=current_user.id,
            is_deleted=False,
        ).first()
        if not binding:
            return jsonify(flag=False, msg='无权限'), 403

    page = max(1, request.args.get('page', 1, type=int))
    per_page = min(max(1, request.args.get('per_page', 100, type=int)), 500)
    live_session = get_live_session(device_id)
    if live_session:
        packets = list(live_session.get('Packets') or [])
        total = len(packets)
        start_index = (page - 1) * per_page
        page_packets = list(reversed(packets))[start_index:start_index + per_page]
        items = [{
            'time': packet.get('Time') or '',
            'timeIso': packet.get('TimeIso') or '',
            'value': packet.get('Value'),
            'showValue': packet.get('ShowValue'),
            'deviceCode': packet.get('DeviceCode'),
            'unitCode': packet.get('UnitCode'),
        } for packet in page_packets]
        return jsonify(
            flag=True,
            data=items,
            chartPoints=list(reversed(items)),
            total=total,
            pages=(total + per_page - 1) // per_page if total else 0,
            deviceName=device.name,
            hardwareId=device.hardware_id or '',
            isLive=True,
        )

    session = (
        MonitorMeasurementSession.query.filter_by(
            device_id=device_id,
            status='saved',
            is_deleted=False,
        )
        .order_by(MonitorMeasurementSession.id.desc())
        .first()
    )
    if not session or not get_session_data_store().has_session(session.id):
        return jsonify(
            flag=True, data=[], chartPoints=[], total=0, pages=0,
            deviceName=device.name, hardwareId=device.hardware_id or '',
        )

    _first, last_seq = get_session_data_store().get_stream_range(session.id, device_id)
    total = int(last_seq or 0)
    offset = (page - 1) * per_page
    expected = max(0, total - offset)
    after_seq = max(0, total - offset - per_page)
    page_items, _has_more = read_measurement_items(
        session.id,
        device_id,
        after_seq=after_seq,
        limit=per_page,
    )
    if expected == 0:
        page_items = []
    elif offset + per_page > total and len(page_items) > expected:
        page_items = page_items[-expected:]
    items = [{
        'time': item.get('Time') or '',
        'timeIso': item.get('TimeIso') or '',
        'value': item.get('Value'),
        'showValue': item.get('ShowValue'),
        'deviceCode': item.get('DeviceCode'),
        'unitCode': item.get('UnitCode'),
    } for item in reversed(page_items)]
    return jsonify(
        flag=True,
        data=items,
        chartPoints=list(reversed(items)),
        total=total,
        pages=(total + per_page - 1) // per_page if total else 0,
        deviceName=device.name,
        hardwareId=device.hardware_id or '',
    )
@admin_bp.route('/api/admin/device_activation_records/<int:device_id>', methods=['GET'])
@login_required
def api_device_activation_records(device_id):
    from models.device import Device, DeviceBinding

    device = Device.query.filter_by(id=device_id, is_deleted=False).first()
    if not device:
        return jsonify(flag=False, msg='设备不存在')

    if not current_user.is_admin:
        binding = DeviceBinding.query.filter_by(
            device_id=device_id,
            user_id=current_user.id,
            is_deleted=False,
        ).first()
        if not binding:
            return jsonify(flag=False, msg='无权限'), 403

    page = max(1, request.args.get('page', 1, type=int))
    per_page = min(max(1, request.args.get('per_page', 30, type=int)), 200)
    pagination = paginate_activation_records(device_id, page=page, per_page=per_page)
    return jsonify(
        flag=True,
        data=[serialize_activation_record(record) for record in pagination.items],
        total=pagination.total,
        pages=pagination.pages,
    )


@admin_bp.route('/api/admin/device_export/<int:device_id>')
@login_required
def api_device_export(device_id):
    import csv, io
    from models.device import Device, DeviceBinding
    from models.measurement import MonitorMeasurementSession
    from storage.measurement_records import read_measurement_items
    from storage.sqlite_session_store import get_session_data_store

    device = Device.query.filter_by(id=device_id, is_deleted=False).first()
    if not device:
        return jsonify(flag=False, msg='设备不存在'), 404
    if not current_user.is_admin:
        binding = DeviceBinding.query.filter_by(
            device_id=device_id,
            user_id=current_user.id,
            is_deleted=False,
        ).first()
        if not binding:
            return jsonify(flag=False, msg='无权限'), 403

    session = (
        MonitorMeasurementSession.query.filter_by(
            device_id=device_id,
            status='saved',
            is_deleted=False,
        )
        .order_by(MonitorMeasurementSession.id.desc())
        .first()
    )
    if not session or not get_session_data_store().has_session(session.id):
        return jsonify(flag=False, msg='报告文件不存在'), 404

    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(['序号', '设备名称', '硬件ID', '时间', '数值', '原始值', '设备码', '单位码'])
    after_seq = 0
    idx = 1
    while True:
        items, has_more = read_measurement_items(
            session.id,
            device_id,
            after_seq=after_seq,
            limit=5000,
        )
        if not items:
            break
        for item in items:
            writer.writerow([
                idx, device.name, device.hardware_id or '', item.get('Time'),
                item.get('ShowValue'), item.get('Value'),
                item.get('DeviceCode'), item.get('UnitCode'),
            ])
            idx += 1
        after_seq = int(items[-1].get('Seq') or after_seq)
        if not has_more:
            break

    output.seek(0)
    buf = io.BytesIO(output.getvalue().encode('utf-8-sig'))
    ts = datetime.now().strftime('%Y%m%d_%H%M%S')
    safe_name = device.name.replace('/', '_').replace('\\', '_')
    return send_file(
        buf,
        mimetype='text/csv',
        as_attachment=True,
        download_name=f'{safe_name}_{ts}.csv',
    )

@admin_bp.route('/api/admin/device_live/<int:device_id>')
@login_required
def api_device_live(device_id):
    """SSE: push latest record for a single device every 2 s."""
    import json as _json, time as _time
    from flask import Response, stream_with_context
    from models.device import Device, DeviceBinding, DeviceStreamMeta
    from models.measurement import MonitorMeasurementSession
    from storage.measurement_records import read_measurement_items
    from storage.sqlite_session_store import get_session_data_store

    device = Device.query.filter_by(id=device_id, is_deleted=False).first()
    if not device:
        return jsonify(flag=False, msg='设备不存在'), 404

    if not current_user.is_admin:
        binding = DeviceBinding.query.filter_by(
            device_id=device_id, user_id=current_user.id, is_deleted=False
        ).first()
        if not binding:
            return jsonify(flag=False, msg='无权限'), 403

    @stream_with_context
    def gen():
        while True:
            try:
                db.session.expire_all()  # 修改时间：2026-05-28  修改原因：防止SQLAlchemy会话缓存导致totalPackets不更新
                now = datetime.now(timezone.utc)
                meta = DeviceStreamMeta.query.filter_by(device_id=device_id, is_deleted=False).first()
                show_value = None
                recv_time = None
                device_code = None
                unit_code = None
                total_packets = meta.total_packets if meta else 0
                live_session = get_live_session(device_id)
                live_latest = latest_live_packet(live_session) if live_session else None
                if live_session:
                    live_payload = serialize_live_session(live_session)
                    total_packets = int(live_payload['PacketCount'] or 0)
                    show_value = (live_latest or {}).get('ShowValue')
                    recv_time = _parse_monitor_live_time(
                        (live_latest or {}).get('TimeIso') if live_latest else live_session.get('UpdatedAt')
                    )
                    device_code = (live_latest or {}).get('DeviceCode')
                    unit_code = (live_latest or {}).get('UnitCode')
                else:
                    session = (
                        MonitorMeasurementSession.query
                        .filter_by(device_id=device_id, is_deleted=False)
                        .order_by(MonitorMeasurementSession.id.desc())
                        .first()
                    )
                    if session and get_session_data_store().has_session(session.id):
                        _first, last_seq = get_session_data_store().get_stream_range(
                            session.id, device_id
                        )
                        items, _has_more = read_measurement_items(
                            session.id,
                            device_id,
                            after_seq=max(0, int(last_seq or 1) - 1),
                            limit=1,
                        )
                        latest = items[-1] if items else None
                        if latest:
                            recv_time = _parse_monitor_live_time(latest.get('TimeIso'))
                            show_value = latest.get('ShowValue')
                            device_code = latest.get('DeviceCode')
                            unit_code = latest.get('UnitCode')
                if recv_time and recv_time.tzinfo is None:
                    recv_time = recv_time.replace(tzinfo=timezone.utc)
                is_online = bool(recv_time and (now - recv_time).total_seconds() < 60)
                payload = {
                    'isOnline': is_online,
                    'showValue': show_value,
                    'recvTime': recv_time.isoformat() if recv_time else None,
                    'totalPackets': total_packets,
                    'deviceCode': device_code,
                    'unitCode': unit_code,
                    'serverTime': now.isoformat(),
                }
                yield f"data: {_json.dumps(payload, ensure_ascii=False)}\n\n"
            except Exception:
                pass
            _time.sleep(2)

    return Response(gen(), mimetype='text/event-stream',
                    headers={'Cache-Control': 'no-cache', 'X-Accel-Buffering': 'no'})


# ─── Device Self-Unbind (binding owner or admin) ─────────────────────────────
# 修改时间：2026-05-28  修改原因：允许普通用户在数据看板中解绑自己的设备，清空历史数据

@admin_bp.route('/api/admin/device_self_unbind/<int:binding_id>', methods=['POST'])
@login_required
def api_device_self_unbind(binding_id):
    from models.device import DeviceBinding

    binding = DeviceBinding.query.filter_by(id=binding_id, is_deleted=False).first()
    if not binding:
        return jsonify(flag=False, msg='绑定记录不存在')

    # Allow binding owner or admin
    if not current_user.is_admin and binding.user_id != current_user.id:
        return jsonify(flag=False, msg='权限不足'), 403

    unbind_monitor_device_binding(binding, actor_is_admin=bool(current_user.is_admin))
    db.session.commit()
    _invalidate_monitor_snapshot_cache()
    return jsonify(flag=True, msg='设备已解绑，设备状态已重置')


# ─── Bind New Device (admin or regular user) ────────────────────────────────
# 修改时间：2026-05-28  修改原因：设备管理页支持绑定新的中转设备

@admin_bp.route('/api/admin/device_bind_new', methods=['POST'])
@login_required
def api_device_bind_new():
    import uuid as _uuid
    from models.device import Device, DeviceBinding, DeviceStreamMeta

    data = request.get_json(silent=True) or {}
    hardware_id  = (data.get('hardware_id') or '').strip()
    device_name  = (data.get('device_name') or '').strip()
    target_user_id = current_user.id  # default: bind to self
    if current_user.is_admin:
        tu = data.get('target_user_id')
        if tu:
            try:
                target_user_id = int(tu)
            except (ValueError, TypeError):
                pass

    if not hardware_id or not device_name:
        return jsonify(flag=False, msg='硬件ID和设备名称不能为空')
    if len(hardware_id) > 100:
        return jsonify(flag=False, msg='硬件ID长度不能超过100字符')

    target_user = User.query.filter_by(id=target_user_id, is_deleted=False).first()
    if not target_user:
        return jsonify(flag=False, msg='目标账户不存在')

    device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
    now_utc = datetime.now(timezone.utc)

    if device:
        existing = DeviceBinding.query.filter_by(device_id=device.id, is_deleted=False).first()
        if existing:
            if existing.user_id == target_user_id:
                return jsonify(flag=False, msg='该设备已在该账户下绑定')
            owner = User.query.filter_by(id=existing.user_id, is_deleted=False).first()
            owner_name = owner.login_name if owner else '其他用户'
            return jsonify(flag=False, msg=f'该硬件ID已被账户 [{owner_name}] 绑定，请先解绑或使用迁移功能')
    else:
        device = Device(
            source_type='relay',
            business_device_id=f"relay-{_uuid.uuid4().hex[:16]}",
            hardware_id=hardware_id,
            name=device_name,
            is_manual_created=False,
            is_active=True,
        )
        db.session.add(device)
        db.session.flush()
        db.session.add(DeviceStreamMeta(
            device_id=device.id,
            stream_id=f"stream-{_uuid.uuid4().hex[:24]}",
            total_packets=0,
        ))

    binding = DeviceBinding(
        user_id=target_user_id,
        device_id=device.id,
        binding_source='relay',
        is_owner=True,
        can_view=True,
        can_measure=True,
        can_delete=False,
        can_download=True,
    )
    db.session.add(binding)
    revoke_stale_auto_bind_grants(device.id)
    db.session.commit()
    _invalidate_monitor_snapshot_cache()
    return jsonify(flag=True, msg=f'设备已成功绑定到账户 [{target_user.login_name}]，请激活该设备后再接收数据')


# ═══════════════════════════════════════════════════════════════════════════
# Device Sharing  (分享 / 共享邀请)
# 修改时间：2026-05-28  修改原因：支持用户将设备分享给其他用户，接受分享后绑定
# ═══════════════════════════════════════════════════════════════════════════

@admin_bp.route('/share_invitations')
@login_required
def share_invitations_page():
    # 修改时间：2026-06-12  修改原因：共享邀请页面已合并到数据看板，旧地址保留为兼容跳转
    embed_mode = request.args.get('embed', '0').strip().lower() in ('1', 'true', 'yes')
    if embed_mode:
        return redirect(url_for('admin.monitor_board_page', embed=1))
    return redirect(url_for('admin.monitor_board_page'))


@admin_bp.route('/api/admin/share_invite_count', methods=['GET'])
@login_required
def api_share_invite_count():
    """Pending invitation count badge for navbar."""
    from models.device import DeviceShareInvitation
    count = DeviceShareInvitation.query.filter_by(
        to_user_id=current_user.id, status='pending', is_deleted=False
    ).count()
    return jsonify(flag=True, count=count)


@admin_bp.route('/api/admin/device_share', methods=['POST'])
@login_required
def api_device_share():
    """Owner shares device with another user (creates a pending invitation)."""
    from models.device import Device, DeviceBinding, DeviceShareInvitation
    data = request.get_json(silent=True) or {}
    device_id   = data.get('device_id')
    to_login    = (data.get('to_login') or '').strip()
    if not device_id or not to_login:
        return jsonify(flag=False, msg='参数不完整')

    device = Device.query.filter_by(id=device_id, is_deleted=False).first()
    if not device:
        return jsonify(flag=False, msg='设备不存在')

    # Only the owner binding can share
    my_binding = DeviceBinding.query.filter_by(
        device_id=device_id, user_id=current_user.id, is_owner=True, is_deleted=False
    ).first()
    if not my_binding:
        return jsonify(flag=False, msg='只有设备主用户才能分享此设备')

    target = User.query.filter_by(login_name=to_login, is_deleted=False).first()
    if not target:
        return jsonify(flag=False, msg=f'账户 [{to_login}] 不存在')
    if target.id == current_user.id:
        return jsonify(flag=False, msg='不能将设备分享给自己')

    # Check if target already has a binding
    already = DeviceBinding.query.filter_by(
        device_id=device_id, user_id=target.id, is_deleted=False
    ).first()
    if already:
        return jsonify(flag=False, msg=f'账户 [{to_login}] 已经拥有该设备的访问权')

    # Check for existing pending/accepted invitation
    existing = DeviceShareInvitation.query.filter_by(
        device_id=device_id, to_user_id=target.id, is_deleted=False
    ).filter(DeviceShareInvitation.status.in_(['pending', 'accepted'])).first()
    if existing and existing.status == 'pending':
        return jsonify(flag=False, msg=f'已向账户 [{to_login}] 发送过邀请，等待对方接受')

    invite = DeviceShareInvitation(
        device_id=device_id,
        from_user_id=current_user.id,
        to_user_id=target.id,
        status='pending',
    )
    db.session.add(invite)
    db.session.commit()
    return jsonify(flag=True, msg=f'已向账户 [{to_login}] 发送分享邀请')


@admin_bp.route('/api/admin/device_share_batch', methods=['POST'])
@login_required
def api_device_share_batch():
    """Owner shares multiple devices with another user from the monitor board."""
    from models.device import Device, DeviceBinding, DeviceShareInvitation
    data = request.get_json(silent=True) or {}
    device_ids = data.get('device_ids') or []
    to_login = (data.get('to_login') or '').strip()
    if not device_ids or not to_login:
        return jsonify(flag=False, msg='请选择设备并填写目标账户')

    target = User.query.filter_by(login_name=to_login, is_deleted=False).first()
    if not target:
        return jsonify(flag=False, msg=f'账户 [{to_login}] 不存在')
    if target.id == current_user.id:
        return jsonify(flag=False, msg='不能将设备分享给自己')

    created = 0
    skipped = []
    for raw_id in device_ids:
        try:
            device_id = int(raw_id)
        except (TypeError, ValueError):
            continue
        device = Device.query.filter_by(id=device_id, is_deleted=False).first()
        if not device:
            skipped.append(str(raw_id))
            continue
        owner = DeviceBinding.query.filter_by(
            device_id=device_id, user_id=current_user.id, is_owner=True, is_deleted=False
        ).first()
        if not owner and not current_user.is_admin:
            skipped.append(device.name)
            continue
        already = DeviceBinding.query.filter_by(
            device_id=device_id, user_id=target.id, is_deleted=False
        ).first()
        if already:
            skipped.append(device.name)
            continue
        existing = DeviceShareInvitation.query.filter_by(
            device_id=device_id, to_user_id=target.id, status='pending', is_deleted=False
        ).first()
        if existing:
            skipped.append(device.name)
            continue
        db.session.add(DeviceShareInvitation(
            device_id=device_id,
            from_user_id=current_user.id,
            to_user_id=target.id,
            status='pending',
        ))
        created += 1

    db.session.commit()
    if created == 0:
        return jsonify(flag=False, msg='没有可发送的新共享邀请')
    msg = f'已发送 {created} 个共享邀请'
    if skipped:
        msg += f'，跳过 {len(skipped)} 个不可共享或已存在的设备'
    return jsonify(flag=True, msg=msg)


@admin_bp.route('/api/admin/device_share_list/<int:device_id>', methods=['GET'])
@login_required
def api_device_share_list(device_id):
    """Return users who the device is currently shared with (non-owner bindings)."""
    from models.device import Device, DeviceBinding, DeviceShareInvitation
    device = Device.query.filter_by(id=device_id, is_deleted=False).first()
    if not device:
        return jsonify(flag=False, msg='设备不存在')

    # Only owner can view shares
    owner = DeviceBinding.query.filter_by(
        device_id=device_id, user_id=current_user.id, is_owner=True, is_deleted=False
    ).first()
    if not owner and not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足')

    # Active shared bindings (is_owner=False)
    shared_bindings = (
        db.session.query(DeviceBinding, User)
        .join(User, DeviceBinding.user_id == User.id)
        .filter(DeviceBinding.device_id == device_id)
        .filter(DeviceBinding.is_owner == False)
        .filter(DeviceBinding.is_deleted == False)
        .filter(User.is_deleted == False)
        .all()
    )

    # Pending invitations
    pending_invites = (
        db.session.query(DeviceShareInvitation, User)
        .join(User, DeviceShareInvitation.to_user_id == User.id)
        .filter(DeviceShareInvitation.device_id == device_id)
        .filter(DeviceShareInvitation.status == 'pending')
        .filter(DeviceShareInvitation.is_deleted == False)
        .all()
    )

    result = {
        'shared': [
            {
                'bindingId': b.id,
                'userId': u.id,
                'loginName': u.login_name,
                'realName': u.real_name or u.login_name,
            }
            for b, u in shared_bindings
        ],
        'pending': [
            {
                'inviteId': inv.id,
                'userId': u.id,
                'loginName': u.login_name,
                'realName': u.real_name or u.login_name,
            }
            for inv, u in pending_invites
        ],
    }
    return jsonify(flag=True, data=result)


@admin_bp.route('/api/admin/device_share_revoke/<int:binding_id>', methods=['POST'])
@login_required
def api_device_share_revoke(binding_id):
    """Owner revokes a shared binding (non-owner binding)."""
    from models.device import DeviceBinding
    binding = DeviceBinding.query.filter_by(id=binding_id, is_owner=False, is_deleted=False).first()
    if not binding:
        return jsonify(flag=False, msg='共享记录不存在')
    # Only the owner of the device can revoke
    owner = DeviceBinding.query.filter_by(
        device_id=binding.device_id, user_id=current_user.id, is_owner=True, is_deleted=False
    ).first()
    if not owner and not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足，只有主用户可以解除分享')
    binding.is_deleted = True
    binding.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='已解除分享')


@admin_bp.route('/api/admin/device_share_invite_cancel/<int:invite_id>', methods=['POST'])
@login_required
def api_device_share_invite_cancel(invite_id):
    """Owner cancels a pending invitation."""
    from models.device import DeviceShareInvitation, DeviceBinding
    invite = DeviceShareInvitation.query.filter_by(id=invite_id, status='pending', is_deleted=False).first()
    if not invite:
        return jsonify(flag=False, msg='邀请不存在或已处理')
    owner = DeviceBinding.query.filter_by(
        device_id=invite.device_id, user_id=current_user.id, is_owner=True, is_deleted=False
    ).first()
    if not owner and not current_user.is_admin:
        return jsonify(flag=False, msg='权限不足')
    invite.status = 'cancelled'
    invite.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='邀请已撤回')


@admin_bp.route('/api/admin/share_invitations', methods=['GET'])
@login_required
def api_share_invitations():
    """List all share invitations received by current user."""
    from models.device import DeviceShareInvitation, Device
    rows = (
        db.session.query(DeviceShareInvitation, Device, User)
        .join(Device, DeviceShareInvitation.device_id == Device.id)
        .join(User, DeviceShareInvitation.from_user_id == User.id)
        .filter(DeviceShareInvitation.to_user_id == current_user.id)
        .filter(DeviceShareInvitation.is_deleted == False)
        .filter(DeviceShareInvitation.status.in_(['pending', 'accepted', 'rejected']))
        .order_by(DeviceShareInvitation.create_date_time.desc())
        .all()
    )
    data = []
    for inv, dev, from_user in rows:
        data.append({
            'inviteId': inv.id,
            'status': inv.status,
            'deviceId': dev.id,
            'deviceName': dev.name,
            'hardwareId': dev.hardware_id or '',
            'fromLoginName': from_user.login_name,
            'fromRealName': from_user.real_name or from_user.login_name,
            'time': inv.create_date_time.strftime('%Y-%m-%d %H:%M') if inv.create_date_time else '',
        })
    return jsonify(flag=True, data=data)


@admin_bp.route('/api/admin/share_invite_accept/<int:invite_id>', methods=['POST'])
@login_required
def api_share_invite_accept(invite_id):
    """Accept a share invitation → creates a DeviceBinding with is_owner=False."""
    from models.device import DeviceShareInvitation, DeviceBinding
    invite = DeviceShareInvitation.query.filter_by(
        id=invite_id, to_user_id=current_user.id, status='pending', is_deleted=False
    ).first()
    if not invite:
        return jsonify(flag=False, msg='邀请不存在或已处理')

    # Guard: already bound
    already = DeviceBinding.query.filter_by(
        device_id=invite.device_id, user_id=current_user.id, is_deleted=False
    ).first()
    if not already:
        binding = DeviceBinding(
            user_id=current_user.id,
            device_id=invite.device_id,
            binding_source='share',
            is_owner=False,
            can_view=True,
            can_measure=False,
            can_delete=False,
            can_download=True,
        )
        db.session.add(binding)

    invite.status = 'accepted'
    invite.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    _invalidate_monitor_snapshot_cache()
    return jsonify(flag=True, msg='已接受分享，设备已添加到您的列表')


@admin_bp.route('/api/admin/share_invite_reject/<int:invite_id>', methods=['POST'])
@login_required
def api_share_invite_reject(invite_id):
    """Reject a share invitation."""
    from models.device import DeviceShareInvitation
    invite = DeviceShareInvitation.query.filter_by(
        id=invite_id, to_user_id=current_user.id, status='pending', is_deleted=False
    ).first()
    if not invite:
        return jsonify(flag=False, msg='邀请不存在或已处理')
    invite.status = 'rejected'
    invite.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='已拒绝分享邀请')

# ════════════════════════════════════════════════════════════════════════════════
# 修改时间：2026-05-30  修改原因：新增会员系统管理路由
# 包括：收款账户、会员套餐、激活卡类别与批量生成/导出、激活记录、手动授予会员
# ════════════════════════════════════════════════════════════════════════════════

# ──────────────────────────────────────────────────────────────
# 收款账户管理
# ──────────────────────────────────────────────────────────────

@admin_bp.route('/membership/user-center')
@login_required
def membership_user_center():
    # 修改时间：2026-06-12  修改原因：会员中心设备激活已集成到数据看板，旧入口兼容跳转
    embed_mode = request.args.get('embed', '0').strip().lower() in ('1', 'true', 'yes')
    if embed_mode:
        return redirect(url_for('admin.monitor_board_page', embed=1))
    return redirect(url_for('admin.monitor_board_page'))

@admin_bp.route('/membership/payment-accounts')
@login_required
def membership_payment_accounts():
    if not current_user.is_admin:
        flash('无权限访问', 'danger')
        return redirect(url_for('admin.dashboard'))
    flash('收款账户菜单已停用，请使用卡密激活。', 'warning')
    return redirect(url_for('admin.system_settings_page'))


@admin_bp.route('/api/admin/membership/payment-accounts', methods=['POST'])
@login_required
def api_payment_account_save():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    return jsonify(flag=False, msg='收款账户已停用，请使用卡密激活'), 410
    # 修改时间：2026-05-31  修改原因：改为保存商户参数（下单+回调验签）而非收款码URL
    data = request.get_json(silent=True) or {}
    aid = data.get('id')
    channel = (data.get('channel') or '').strip().lower()
    account_name = (data.get('account_name') or '').strip()
    account_number = (data.get('account_number') or '').strip()
    note = (data.get('note') or '').strip()
    merchant_id = (data.get('merchant_id') or '').strip()
    app_id = (data.get('app_id') or '').strip()
    notify_url = (data.get('notify_url') or '').strip()
    gateway_url = (data.get('gateway_url') or '').strip()
    cert_serial_no = (data.get('cert_serial_no') or '').strip()
    api_v3_key = (data.get('api_v3_key') or '').strip()
    merchant_private_key_pem = (data.get('merchant_private_key_pem') or '').strip()
    platform_public_key_pem = (data.get('platform_public_key_pem') or '').strip()

    if channel not in ('wechat', 'alipay'):
        return jsonify(flag=False, msg='渠道类型只支持 wechat 或 alipay')
    if not account_name:
        return jsonify(flag=False, msg='收款人姓名不能为空')

    if aid:
        obj = PaymentAccount.query.filter_by(id=aid, is_deleted=False).first()
        if not obj:
            return jsonify(flag=False, msg='记录不存在')
    else:
        obj = PaymentAccount()
        db.session.add(obj)

    if channel == 'wechat':
        if api_v3_key and len(api_v3_key) != 32:
            return jsonify(flag=False, msg='微信 APIv3 Key 必须是 32 位字符串')
        if not aid and not merchant_private_key_pem:
            return jsonify(flag=False, msg='微信商户私钥不能为空')
        if not aid and not platform_public_key_pem:
            return jsonify(flag=False, msg='微信平台公钥不能为空')
    if channel == 'alipay':
        if not aid and not merchant_private_key_pem:
            return jsonify(flag=False, msg='支付宝应用私钥不能为空')
        if not aid and not platform_public_key_pem:
            return jsonify(flag=False, msg='支付宝公钥不能为空')

    obj.channel = channel
    obj.account_name = account_name
    obj.account_number = account_number
    obj.note = note
    obj.merchant_id = merchant_id
    obj.app_id = app_id
    obj.notify_url = notify_url
    obj.gateway_url = gateway_url
    obj.cert_serial_no = cert_serial_no

    # 修改时间：2026-05-31  修改原因：敏感字段静态加密存储，防止数据库泄露时明文暴露
    enc_seed = current_app.config['PAYMENT_FIELD_ENCRYPTION_KEY']
    if api_v3_key:
        obj.api_v3_key = encrypt_sensitive_text(api_v3_key, enc_seed)
    elif not aid:
        obj.api_v3_key = ''

    if merchant_private_key_pem:
        obj.merchant_private_key_pem = encrypt_sensitive_text(merchant_private_key_pem, enc_seed)
    if platform_public_key_pem:
        obj.platform_public_key_pem = platform_public_key_pem
    obj.is_active = bool(data.get('is_active', True))

    missing = obj.missing_required_fields
    if missing:
        return jsonify(flag=False, msg=f'配置不完整，缺少字段: {", ".join(missing)}')

    obj.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='保存成功', id=obj.id)


@admin_bp.route('/api/admin/membership/payment-accounts/<int:aid>', methods=['DELETE'])
@login_required
def api_payment_account_delete(aid):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    return jsonify(flag=False, msg='收款账户已停用，请使用卡密激活'), 410
    obj = PaymentAccount.query.filter_by(id=aid, is_deleted=False).first()
    if not obj:
        return jsonify(flag=False, msg='记录不存在')
    obj.is_deleted = True
    obj.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='已删除')


# ──────────────────────────────────────────────────────────────
# 会员套餐管理
# ──────────────────────────────────────────────────────────────

@admin_bp.route('/membership/plans')
@login_required
def membership_plans():
    # 修改时间：2026-05-31  修改原因：将“会员套餐”并入激活卡类别管理，旧入口统一跳转
    if not current_user.is_admin:
        flash('Access denied', 'danger')
        return redirect(url_for('admin.dashboard'))
    return redirect(url_for('admin.membership_cards'))


@admin_bp.route('/api/admin/membership/plans', methods=['POST'])
@login_required
def api_plan_save():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    data = request.get_json(silent=True) or {}
    pid = data.get('id')
    name = (data.get('name') or '').strip()
    try:
        amount_yuan = float(data.get('amount_yuan', 0))
        duration_days = int(data.get('duration_days', 0))
        sort_order = int(data.get('sort_order', 0))
    except (ValueError, TypeError):
        return jsonify(flag=False, msg='数值参数格式错误')

    if not name:
        return jsonify(flag=False, msg='套餐名称不能为空')
    if amount_yuan <= 0:
        return jsonify(flag=False, msg='金额必须大于0')
    if duration_days <= 0:
        return jsonify(flag=False, msg='天数必须大于0')

    if pid:
        obj = MembershipPlan.query.filter_by(id=pid, is_deleted=False).first()
        if not obj:
            return jsonify(flag=False, msg='套餐不存在')
    else:
        obj = MembershipPlan()
        db.session.add(obj)

    obj.name = name
    obj.amount_yuan = amount_yuan
    obj.duration_days = duration_days
    obj.description = (data.get('description') or '').strip()
    obj.sort_order = sort_order
    obj.is_active = bool(data.get('is_active', True))
    obj.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='保存成功', id=obj.id)


@admin_bp.route('/api/admin/membership/plans/<int:pid>', methods=['DELETE'])
@login_required
def api_plan_delete(pid):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    obj = MembershipPlan.query.filter_by(id=pid, is_deleted=False).first()
    if not obj:
        return jsonify(flag=False, msg='套餐不存在')
    obj.is_deleted = True
    obj.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='已删除')


# ──────────────────────────────────────────────────────────────
# 激活卡管理（类别 + 批量生成 + 导出）
# ──────────────────────────────────────────────────────────────

@admin_bp.route('/membership/cards')
@login_required
def membership_cards():
    if not current_user.is_admin:
        flash('Access denied', 'danger')
        return redirect(url_for('admin.dashboard'))
    categories = ActivationCardCategory.query.filter_by(is_deleted=False).order_by(
        ActivationCardCategory.sort_order, ActivationCardCategory.id
    ).all()
    return render_template('membership_cards.html', categories=categories)


@admin_bp.route('/membership/card-keys')
@login_required
def membership_card_keys():
    # 修改时间：2026-05-31  修改原因：将卡密列表拆分为独立页面，支持搜索与单卡禁用
    if not current_user.is_admin:
        flash('Access denied', 'danger')
        return redirect(url_for('admin.dashboard'))
    return render_template('membership_card_keys.html')


@admin_bp.route('/membership/config-settings')
@login_required
def membership_config_settings():
    if not current_user.is_admin:
        flash('Access denied', 'danger')
        return redirect(url_for('admin.dashboard'))
    return render_template('membership_config_settings.html')


@admin_bp.route('/api/admin/membership/card-categories', methods=['POST'])
@login_required
def api_card_category_save():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Access denied'), 403
    data = request.get_json(silent=True) or {}
    cid = data.get('id')
    name = (data.get('name') or '').strip()
    try:
        if data.get('duration_value') is not None:
            duration_value = int(data.get('duration_value', 0))
            duration_unit = _normalize_duration_unit(data.get('duration_unit'))
            duration_days = _duration_to_days(duration_value, duration_unit)
        else:
            # Backward compatibility for old clients.
            duration_days = int(data.get('duration_days', 0))
            duration_value = duration_days
            duration_unit = 'day'
        raw_price = data.get('price_yuan', None)
        amount_yuan = Decimal(str(raw_price if raw_price is not None else '0'))
        sort_order = int(data.get('sort_order', 0) or 0)
    except (ValueError, TypeError):
        return jsonify(flag=False, msg='Invalid numeric fields')

    if not name:
        return jsonify(flag=False, msg='Category name is required')
    if duration_value <= 0:
        return jsonify(flag=False, msg='Duration value must be greater than 0')
    if amount_yuan < 0:
        return jsonify(flag=False, msg='Price must not be negative')

    if cid:
        obj = ActivationCardCategory.query.filter_by(id=cid, is_deleted=False).first()
        if not obj:
            return jsonify(flag=False, msg='Category not found')
    else:
        obj = ActivationCardCategory()
        db.session.add(obj)

    obj.name = name
    obj.duration_value = duration_value
    obj.duration_unit = duration_unit
    obj.duration_days = duration_days
    obj.price_yuan = amount_yuan
    obj.sort_order = sort_order
    obj.is_active = bool(data.get('is_active', True))
    obj.description = (data.get('description') or '').strip()
    obj.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='Saved', id=obj.id)


@admin_bp.route('/api/admin/membership/card-categories/<int:cid>', methods=['DELETE'])
@login_required
def api_card_category_delete(cid):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Access denied'), 403
    obj = ActivationCardCategory.query.filter_by(id=cid, is_deleted=False).first()
    if not obj:
        return jsonify(flag=False, msg='Category not found')
    obj.is_active = False
    obj.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='Disabled')


@admin_bp.route('/api/admin/membership/cards/generate', methods=['POST'])
@login_required
def api_cards_generate():
    """
    生成单个多设备额度激活卡。
    count 表示该卡密可激活的设备数量，不表示生成多少条卡密。
    """
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Access denied'), 403
    data = request.get_json(silent=True) or {}
    category_id = data.get('category_id')
    try:
        count = int(data.get('count', 0))
    except (ValueError, TypeError):
        return jsonify(flag=False, msg='Invalid count')
    generation_note = (data.get('generation_note') or data.get('note') or '').strip()

    if not category_id:
        return jsonify(flag=False, msg='Category is required')
    if count <= 0 or count > 10000:
        return jsonify(flag=False, msg='Count must be between 1 and 10000')
    if not generation_note:
        return jsonify(flag=False, msg='用户备注不能为空')

    category = ActivationCardCategory.query.filter_by(id=category_id, is_deleted=False).first()
    if not category:
        return jsonify(flag=False, msg='Category not found')
    if not category.is_active:
        return jsonify(flag=False, msg='Category is disabled')

    batch_tag = datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')
    seed = current_app.config.get('PAYMENT_FIELD_ENCRYPTION_KEY') or current_app.config.get('SECRET_KEY') or ''
    for _ in range(10):
        plaintext = _build_signed_card_code(category, count)
        code_hash = ActivationCard.hash_code(plaintext)
        if not ActivationCard.query.filter_by(code_hash=code_hash).first():
            break
    else:
        return jsonify(flag=False, msg='Generate failed, please retry')

    card = ActivationCard(
        category_id=category.id,
        code_hash=code_hash,
        batch_tag=batch_tag,
        card_name_snapshot=category.name,
        duration_value_snapshot=category.duration_value,
        duration_unit_snapshot=category.duration_unit,
        duration_days_snapshot=category.duration_days,
        price_yuan_snapshot=Decimal('0'),
        activation_limit=count,
        generation_note=generation_note[:500],
        plaintext_code_encrypted=encrypt_sensitive_text(plaintext, seed),
    )
    db.session.add(card)

    db.session.commit()

    # 返回 CSV 内容（Base64 编码的 CSV 字符串），供前端下载。
    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow([
        'No', 'CardCode', 'CardType', 'DurationValue', 'DurationUnit',
        'DurationLabel', 'DurationDays', 'ActivationLimit', 'Batch', 'GenerationNote',
    ])
    writer.writerow([
        1,
        plaintext,
        category.name,
        category.duration_value,
        category.duration_unit,
        _duration_label_en(category.duration_value, category.duration_unit),
        category.duration_days,
        count,
        batch_tag,
        generation_note,
    ])
    csv_content = output.getvalue()

    import base64
    csv_b64 = base64.b64encode(csv_content.encode('utf-8-sig')).decode('ascii')

    return jsonify(
        flag=True,
        msg='Generated 1 card',
        batch_tag=batch_tag,
        count=1,
        activation_limit=count,
        card_id=card.id,
        card_code=plaintext,
        csv_filename=f'activation_cards_{batch_tag}.csv',
        csv_base64=csv_b64,
    )


@admin_bp.route('/api/admin/membership/cards')
@login_required
def api_cards_list():
    """列出某类别下的激活卡（分页，不返回明文）"""
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Access denied'), 403
    category_id = request.args.get('category_id', type=int)
    batch_tag = request.args.get('batch_tag', '').strip()
    is_used = request.args.get('is_used', type=int)
    is_disabled = request.args.get('is_disabled', type=int)
    page = request.args.get('page', 1, type=int)
    per_page = min(request.args.get('per_page', 50, type=int), 200)

    query = ActivationCard.query.filter_by(is_deleted=False)
    if category_id:
        query = query.filter_by(category_id=category_id)
    if batch_tag:
        query = query.filter_by(batch_tag=batch_tag)
    if is_used in (0, 1):
        query = query.filter_by(is_used=bool(is_used))
    if is_disabled in (0, 1):
        query = query.filter_by(is_disabled=bool(is_disabled))
    query = query.order_by(ActivationCard.id.desc())

    total = query.count()
    cards = query.offset((page - 1) * per_page).limit(per_page).all()

    return jsonify(flag=True, total=total, page=page, per_page=per_page, data=[
        _serialize_card_row(c) for c in cards
    ])


@admin_bp.route('/api/admin/membership/cards/summary', methods=['GET'])
@login_required
def api_cards_summary():
    # 修改时间：2026-05-31  修改原因：卡密列表页展示统计总览（总量/已激活/未激活/已禁用）
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Access denied'), 403

    base = ActivationCard.query.filter_by(is_deleted=False)
    total = base.count()
    used = base.filter_by(is_used=True).count()
    disabled = base.filter_by(is_disabled=True).count()
    unused = base.filter_by(is_used=False, is_disabled=False).count()
    activation_limit_total = sum(c.activation_limit_effective for c in base.all())
    activated_total = ActivationCardUsage.query.filter_by(is_deleted=False).count()
    return jsonify(flag=True, data={
        'total': total,
        'used': used,
        'unused': unused,
        'disabled': disabled,
        'activation_limit_total': activation_limit_total,
        'activated_total': activated_total,
        'remaining_total': max(0, activation_limit_total - activated_total),
    })


@admin_bp.route('/api/admin/membership/cards/search', methods=['GET'])
@login_required
def api_cards_search():
    # 修改时间：2026-07-08  修改原因：卡密列表搜索支持生成备注和激活码备注
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Access denied'), 403

    query_text = (request.args.get('query') or '').strip()
    status = (request.args.get('status') or '').strip().lower()  # all/used/unused/disabled
    page = request.args.get('page', 1, type=int)
    per_page = min(request.args.get('per_page', 20, type=int), 100)

    query = ActivationCard.query.filter_by(is_deleted=False)
    used_count_sq = (
        db.session.query(db.func.count(ActivationCardUsage.id))
        .filter(
            ActivationCardUsage.card_id == ActivationCard.id,
            ActivationCardUsage.is_deleted.is_(False),
        )
        .correlate(ActivationCard)
        .scalar_subquery()
    )
    limit_expr = db.func.coalesce(ActivationCard.activation_limit, 1)

    if status == 'used' or status == 'used_up':
        query = query.filter(
            ActivationCard.is_disabled.is_(False),
            db.or_(ActivationCard.is_used.is_(True), used_count_sq >= limit_expr),
        )
    elif status == 'unused':
        query = query.filter(
            ActivationCard.is_disabled.is_(False),
            used_count_sq == 0,
        )
    elif status == 'partial':
        query = query.filter(
            ActivationCard.is_disabled.is_(False),
            used_count_sq > 0,
            used_count_sq < limit_expr,
        )
    elif status == 'disabled':
        query = query.filter_by(is_disabled=True)

    if query_text:
        filters = [
            ActivationCard.batch_tag.contains(query_text),
            ActivationCard.generation_note.contains(query_text),
            ActivationCard.admin_note.contains(query_text),
            ActivationCardCategory.name.contains(query_text),
        ]
        if query_text.isdigit():
            filters.append(ActivationCard.id == int(query_text))
        if query_text.upper().startswith('LTMC-'):
            filters.append(ActivationCard.code_hash == ActivationCard.hash_code(query_text))
        query = query.outerjoin(
            ActivationCardCategory,
            ActivationCard.category_id == ActivationCardCategory.id,
        ).filter(db.or_(*filters))

    query = query.order_by(ActivationCard.id.desc())
    total = query.count()
    rows = query.offset((page - 1) * per_page).limit(per_page).all()

    return jsonify(flag=True, total=total, page=page, per_page=per_page, data=[
        _serialize_card_row(c) for c in rows
    ])


@admin_bp.route('/api/admin/membership/cards/disable', methods=['POST'])
@login_required
def api_cards_disable():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Access denied'), 403
    data = request.get_json(silent=True) or {}
    card_code = (data.get('card_code') or '').strip()
    reason = (data.get('reason') or '').strip()
    if not card_code:
        return jsonify(flag=False, msg='Card code is required')

    code_hash = ActivationCard.hash_code(card_code)
    card = ActivationCard.query.filter_by(code_hash=code_hash, is_deleted=False).first()
    if not card:
        return jsonify(flag=False, msg='Card not found')
    if card.is_disabled:
        return jsonify(flag=False, msg='Card is already disabled')

    card.is_disabled = True
    card.disabled_at = datetime.now(timezone.utc)
    card.disabled_by_user_id = current_user.id
    card.disabled_reason = reason[:255] if reason else 'Revoked by administrator'
    card.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='Card disabled')


@admin_bp.route('/api/admin/membership/cards/<int:card_id>/disable', methods=['POST'])
@login_required
def api_cards_disable_by_id(card_id):
    # 修改时间：2026-05-31  修改原因：支持在卡密列表中直接按卡密ID禁用单张卡
    if not current_user.is_admin:
        return jsonify(flag=False, msg='Access denied'), 403
    data = request.get_json(silent=True) or {}
    reason = (data.get('reason') or '').strip()

    card = ActivationCard.query.filter_by(id=card_id, is_deleted=False).first()
    if not card:
        return jsonify(flag=False, msg='Card not found')
    if card.is_disabled:
        return jsonify(flag=False, msg='Card is already disabled')

    card.is_disabled = True
    card.disabled_at = datetime.now(timezone.utc)
    card.disabled_by_user_id = current_user.id
    card.disabled_reason = reason[:255] if reason else 'Revoked by administrator'
    card.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='Card disabled')


# ──────────────────────────────────────────────────────────────
# 激活记录
# ──────────────────────────────────────────────────────────────

@admin_bp.route('/membership/records')
@login_required
def membership_records():
    if not current_user.is_admin:
        flash('无权限访问', 'danger')
        return redirect(url_for('admin.dashboard'))
    users = User.query.filter_by(is_deleted=False).order_by(User.login_name).all()
    return render_template('membership_records.html', users=users)


@admin_bp.route('/api/admin/membership/records')
@login_required
def api_membership_records():
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403

    user_id = request.args.get('user_id', type=int)
    user_keyword = (request.args.get('user_keyword') or '').strip()
    action_type = (request.args.get('action_type') or '').strip().lower()
    start_date = (request.args.get('start_date') or '').strip()
    end_date = (request.args.get('end_date') or '').strip()
    page = request.args.get('page', 1, type=int)
    per_page = min(request.args.get('per_page', 20, type=int), 100)

    # 修改时间：2026-07-08  修改原因：微信/支付宝功能下线后移除充值类型和充值渠道过滤

    query = MembershipRecord.query.filter_by(is_deleted=False)
    if user_id:
        query = query.filter_by(user_id=user_id)

    if user_keyword:
        query = query.join(User, MembershipRecord.user_id == User.id).filter(
            db.or_(
                User.login_name.contains(user_keyword),
                User.real_name.contains(user_keyword),
                User.email.contains(user_keyword),
            )
        )

    if action_type in ('card', 'admin_grant', 'free_grant'):
        query = query.filter(MembershipRecord.activation_type == action_type)

    if start_date:
        try:
            start_dt = datetime.strptime(start_date, '%Y-%m-%d')
            query = query.filter(MembershipRecord.create_date_time >= start_dt)
        except ValueError:
            pass
    if end_date:
        try:
            end_dt = datetime.strptime(end_date, '%Y-%m-%d') + timedelta(days=1)
            query = query.filter(MembershipRecord.create_date_time < end_dt)
        except ValueError:
            pass

    query = query.order_by(MembershipRecord.id.desc())

    total = query.count()
    records = query.offset((page - 1) * per_page).limit(per_page).all()

    def _action_label(r):
        if r.activation_type == 'payment':
            return '历史记录'
        if r.activation_type == 'card':
            return '卡密激活'
        if r.activation_type == 'free_grant':
            return '免费激活'
        if r.activation_type == 'admin_grant':
            return '管理员授予'
        return r.activation_type or '-'

    return jsonify(flag=True, total=total, page=page, per_page=per_page, data=[{
        'id': r.id,
        'activation_type': '激活卡' if r.activation_type == 'card' else _action_label(r),
        'activation_type_code': r.activation_type,
        'action_type': r.activation_type,
        'action_label': _action_label(r),
        'user': r.user.login_name if r.user else '',
        'user_real_name': r.user.real_name if r.user else '',
        'user_email': r.user.email if r.user else '',
        'duration_days': r.duration_days,
        'expire_before': r.start_date.strftime('%Y-%m-%d %H:%M') if r.start_date else '-',
        'expire_after': r.end_date.strftime('%Y-%m-%d %H:%M') if r.end_date else '-',
        'card_type': r.ref_card.card_name_snapshot if r.ref_card and r.ref_card.card_name_snapshot else (r.ref_card.category.name if r.ref_card and r.ref_card.category else None),
        'card_id': r.ref_card.id if r.ref_card else None,
        'action_time': r.create_date_time.strftime('%Y-%m-%d %H:%M:%S') if r.create_date_time else '',
        'note': r.note or '',
        'operator': r.operator.login_name if r.operator else '-',
    } for r in records])


# ──────────────────────────────────────────────────────────────
# 手动授予会员
# ──────────────────────────────────────────────────────────────

@admin_bp.route('/api/admin/membership/grant', methods=['POST'])
@login_required
def api_membership_grant():
    """管理员手动设定用户会员到期日"""
    # 修改时间：2026-05-31  修改原因：改为接受 target_expire（精确日期），同时向下兼容 duration_days
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    data = request.get_json(silent=True) or {}
    user_id = data.get('user_id')
    note = (data.get('note') or '').strip()
    target_expire_str = (data.get('target_expire') or '').strip()   # YYYY-MM-DD

    if not user_id:
        return jsonify(flag=False, msg='请选择用户')

    target_user = User.query.filter_by(id=user_id, is_deleted=False).first()
    if not target_user:
        return jsonify(flag=False, msg='用户不存在')

    now = datetime.now(timezone.utc)
    membership = UserMembership.query.filter_by(user_id=user_id, is_deleted=False).first()
    if not membership:
        membership = UserMembership(user_id=user_id)
        db.session.add(membership)

    current_expire = membership.expire_at
    if current_expire and current_expire.tzinfo is None:
        current_expire = current_expire.replace(tzinfo=timezone.utc)

    if target_expire_str:
        try:
            new_expire = datetime.strptime(target_expire_str, '%Y-%m-%d').replace(
                hour=23, minute=59, second=59, tzinfo=timezone.utc
            )
        except ValueError:
            return jsonify(flag=False, msg='日期格式错误，请使用 YYYY-MM-DD')
        if new_expire <= now:
            return jsonify(flag=False, msg='到期日必须晚于当前时间')
    else:
        # 向下兼容 duration_days
        try:
            duration_days = int(data.get('duration_days', 0))
        except (ValueError, TypeError):
            return jsonify(flag=False, msg='请提供 target_expire 或 duration_days')
        if duration_days <= 0:
            return jsonify(flag=False, msg='天数必须大于0')
        base = current_expire if (current_expire and current_expire > now) else now
        new_expire = base + timedelta(days=duration_days)

    start_date = current_expire if (current_expire and current_expire > now) else now
    duration_days = max(1, (new_expire - start_date).days)
    membership.expire_at = new_expire

    record = MembershipRecord(
        user_id=user_id,
        activation_type='admin_grant',
        duration_days=duration_days,
        start_date=start_date,
        end_date=new_expire,
        operator_id=current_user.id,
        note=note or f'管理员 {current_user.login_name} 手动授予',
    )
    db.session.add(record)
    db.session.commit()

    return jsonify(
        flag=True,
        msg=f'已将 {target_user.login_name} 会员到期日设为 {new_expire.strftime("%Y-%m-%d")}',
        expire_at=new_expire.strftime('%Y-%m-%d'),
    )


@admin_bp.route('/api/admin/membership/user-status')
@login_required
def api_user_membership_status():
    """获取所有用户的会员到期状态，供记录页展示"""
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    now = datetime.now(timezone.utc)
    memberships = UserMembership.query.filter_by(is_deleted=False).all()
    result = {}
    for m in memberships:
        exp = m.expire_at
        if exp and exp.tzinfo is None:
            exp = exp.replace(tzinfo=timezone.utc)
        result[m.user_id] = {
            'expire_at': exp.strftime('%Y-%m-%d') if exp else None,
            'is_active': (exp > now) if exp else False,
        }
    return jsonify(flag=True, data=result)


@admin_bp.route('/api/admin/membership/users-full')
@login_required
def api_membership_users_full():
    # 修改时间：2026-05-31  修改原因：为手动授予会员弹框提供带会员状态的完整用户列表
    """返回所有用户及其当前会员状态，供授予弹框展示"""
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    now = datetime.now(timezone.utc)
    users = User.query.filter_by(is_deleted=False).order_by(User.login_name).all()
    membership_map = {
        m.user_id: m for m in UserMembership.query.filter_by(is_deleted=False).all()
    }
    result = []
    for u in users:
        m = membership_map.get(u.id)
        exp = None
        is_active = False
        if m and m.expire_at:
            exp = m.expire_at
            if exp.tzinfo is None:
                exp = exp.replace(tzinfo=timezone.utc)
            is_active = exp > now
        result.append({
            'id': u.id,
            'login_name': u.login_name,
            'real_name': u.real_name or '-',
            'email': u.email or '-',
            'expire_at': exp.strftime('%Y-%m-%d') if exp else None,
            'is_active': is_active,
        })
    return jsonify(flag=True, data=result)


@admin_bp.route('/api/admin/membership/cards/<int:card_id>/detail')
@login_required
def api_card_detail(card_id):
    # 修改时间：2026-05-31  修改原因：为卡密列表"详情"按钮提供完整激活信息（卡创建/激活时间、前后有效期）
    """返回单张卡详细信息及关联的激活记录"""
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    card = ActivationCard.query.filter_by(id=card_id, is_deleted=False).first()
    if not card:
        return jsonify(flag=False, msg='卡不存在'), 404

    row = _serialize_card_row(card)
    usages = ActivationCardUsage.query.filter_by(
        card_id=card.id,
        is_deleted=False,
    ).order_by(ActivationCardUsage.id.desc()).all()
    row['usages'] = [{
        'id': u.id,
        'device_id': u.device_id,
        'device_name': u.device.name if u.device else '',
        'business_device_id': u.device.business_device_id if u.device else '',
        'hardware_id': u.device.hardware_id if u.device else '',
        'user': u.user.login_name if u.user else '',
        'user_real_name': u.user.real_name if u.user else '',
        'activated_at': u.activated_at.strftime('%Y-%m-%d %H:%M:%S') if u.activated_at else '',
        'expire_before': u.expire_before.strftime('%Y-%m-%d %H:%M:%S') if u.expire_before else '',
        'expire_after': u.expire_after.strftime('%Y-%m-%d %H:%M:%S') if u.expire_after else '',
        'note': u.note or '',
    } for u in usages]
    return jsonify(flag=True, data=row)


@admin_bp.route('/api/admin/membership/cards/<int:card_id>', methods=['POST'])
@login_required
def api_card_update(card_id):
    if not current_user.is_admin:
        return jsonify(flag=False, msg='无权限'), 403
    card = ActivationCard.query.filter_by(id=card_id, is_deleted=False).first()
    if not card:
        return jsonify(flag=False, msg='卡不存在'), 404

    data = request.get_json(silent=True) or {}
    used_count = activation_card_usage_count(card.id)

    if 'activation_limit' in data:
        try:
            next_limit = int(data.get('activation_limit'))
        except (TypeError, ValueError):
            return jsonify(flag=False, msg='总激活数格式错误')
        if next_limit < used_count:
            return jsonify(flag=False, msg=f'总激活数不能小于已激活数 {used_count}')
        if next_limit <= 0:
            return jsonify(flag=False, msg='总激活数必须大于0')
        card.activation_limit = next_limit
        card.is_used = used_count >= next_limit

    if 'admin_note' in data:
        card.admin_note = (data.get('admin_note') or '').strip()[:500]

    card.update_date_time = datetime.now(timezone.utc)
    db.session.commit()
    return jsonify(flag=True, msg='Saved', data=_serialize_card_row(card))
