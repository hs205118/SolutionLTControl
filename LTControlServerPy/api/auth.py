from flask import Blueprint, request, jsonify
from datetime import datetime, timezone, timedelta
from extensions import db
from models.user import User, UserRole
from models.log import VerificationCode
from i18n import message
from utils import hash_password, needs_password_upgrade, verify_password, generate_jwt, decode_jwt, jwt_required
from profile_config import get_user_profile_config
from security_rate_limit import login_attempts, verification_attempts
import logging

logger = logging.getLogger(__name__)

auth_bp = Blueprint('auth', __name__)


@auth_bp.route('/login', methods=['POST'])
def login():
    data = request.get_json(silent=True) or {}
    user_code = data.get('UserCode', '').strip()
    user_pwd = data.get('UserPwd', '').strip()
    if not user_code or not user_pwd:
        logger.warning(f'Login attempt with empty credentials from {request.remote_addr}')
        return jsonify(Success=False, Message=message('auth.credentials_required'))

    rate_key = (request.remote_addr or '-', user_code.lower())
    retry_after = login_attempts.retry_after(rate_key)
    if retry_after:
        return jsonify(Success=False, Message=f'Too many login attempts. Retry in {retry_after} seconds.'), 429

    # Support login by account or email
    user = User.query.filter_by(login_name=user_code, is_deleted=False).first()
    if not user and '@' in user_code:
        user = User.query.filter_by(email=user_code, is_deleted=False).first()
    if not user:
        login_attempts.record_failure(rate_key)
        logger.warning(f'Login failed: user not found [{user_code}] from {request.remote_addr}')
        return jsonify(Success=False, Message=message('auth.user_not_found'))
    if user.status == 3:
        logger.warning(f'Login failed: user disabled [{user_code}]')
        return jsonify(Success=False, Message=message('auth.user_disabled'))
    if user.status == 1:
        logger.warning(f'Login failed: user not activated [{user_code}]')
        return jsonify(Success=False, Message=message('auth.user_not_activated'))

    if not verify_password(user.password, user_pwd):
        login_attempts.record_failure(rate_key)
        logger.warning(f'Login failed: wrong password [{user_code}] from {request.remote_addr}')
        return jsonify(Success=False, Message=message('auth.password_incorrect'))

    login_attempts.clear(rate_key)
    if needs_password_upgrade(user.password):
        user.password = hash_password(user_pwd)
        user.update_date_time = datetime.now(timezone.utc)
        db.session.commit()

    token = generate_jwt(user.id, user.real_name, user.login_name)
    logger.info(f'Login success: [{user.login_name}] (id={user.id}) from {request.remote_addr}')
    # 2026-04-16: Return UserCode (login_name) so APP always uses account name for sync,
    # even when user logs in with email
    return jsonify(
        Success=True,
        Message=message('auth.login_success'),
        UserName=user.real_name,
        UserCode=user.login_name,
        Token=token,
        # 修改时间：2026-07-06  修改原因：用户每次登录时需要同时拿到账号最新个人中心配置，客户端静默刷新本机配置。
        ProfileConfig=get_user_profile_config(user.id),
    )


@auth_bp.route('/authToken', methods=['GET'])
def auth_token():
    auth = request.headers.get('Authorization', '')
    if not auth.startswith('Bearer '):
        return jsonify(Success=False, Message='Missing token')
    token = auth[7:]
    try:
        payload = decode_jwt(token)
    except Exception:
        return jsonify(Success=False, Message='Invalid or expired token'), 401

    try:
        user = User.query.filter_by(id=int(payload['sub']), is_deleted=False).first()
        if not user or user.status != 2:
            return jsonify(Success=False, Message='Invalid or expired token')
        return jsonify(
            Success=True,
            Message='Token valid',
            UserId=str(user.id),
            UserName=user.real_name,
            UserCode=user.login_name,
            # Validation must not extend the access-token lifetime. A separate,
            # revocable refresh-token flow is required for persistent sessions.
            Token=token,
            # 修改时间：2026-07-06  修改原因：token 自动校验也是一次隐式登录入口，需要顺带同步账号个人中心配置。
            ProfileConfig=get_user_profile_config(user.id),
        )
    except Exception:
        return jsonify(Success=False, Message='Invalid or expired token')


@auth_bp.route('/register', methods=['POST'])
def register():
    data = request.get_json(silent=True) or {}
    user_code = data.get('UserCode', '').strip()
    user_name = data.get('UserName', '').strip()
    email = data.get('Email', '').strip()
    user_pwd = data.get('UserPwd', '').strip()

    if not all([user_code, user_name, user_pwd]):
        return jsonify(Success=False, Message=message('auth.register_required'))

    existing = User.query.filter_by(login_name=user_code, is_deleted=False).first()
    if existing:
        logger.warning(f'Register failed: username exists [{user_code}]')
        return jsonify(Success=False, Message=message('auth.username_exists'))

    if email:
        existing_email = User.query.filter_by(email=email, is_deleted=False).first()
        if existing_email:
            logger.warning(f'Register failed: email exists [{email}]')
            return jsonify(Success=False, Message=message('auth.email_exists'))

    user = User(
        login_name=user_code,
        real_name=user_name,
        email=email,
        password=hash_password(user_pwd),
        status=2,
    )
    db.session.add(user)
    db.session.flush()

    user_role = UserRole(user_id=user.id, role_id=2)
    db.session.add(user_role)
    db.session.commit()

    logger.info(f'Register success: [{user_code}] email=[{email}] from {request.remote_addr}')
    return jsonify(Success=True, Message=message('auth.register_success'))


@auth_bp.route('/forgot_password/send_code', methods=['POST'])
def api_forgot_password_send_code():
    """Send verification code for mobile app forgot password."""
    from email_utils import generate_verification_code, send_verification_email

    data = request.get_json(silent=True) or {}
    email = data.get('Email', '').strip()
    if not email:
        return jsonify(Success=False, Message=message('auth.email_required'))

    user = User.query.filter_by(email=email, is_deleted=False).first()
    if not user:
        return jsonify(Success=False, Message=message('auth.email_not_registered'))

    # Rate limit: 60 seconds
    recent = VerificationCode.query.filter_by(email=email, used=False).order_by(
        VerificationCode.created_at.desc()).first()
    if recent and not recent.is_expired:
        elapsed = (datetime.now(timezone.utc) - recent.created_at.replace(tzinfo=timezone.utc)).total_seconds()
        if elapsed < 60:
            return jsonify(Success=False, Message=message('auth.retry_later', seconds=int(60 - elapsed)))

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
        logger.error(f'Forgot password: send email failed to [{email}]: {e}')
        return jsonify(Success=False, Message=message('auth.email_send_failed', error=str(e)))

    logger.info(f'Forgot password: code sent to [{email}]')
    return jsonify(Success=True, Message=message('auth.verification_sent'))


@auth_bp.route('/forgot_password/reset', methods=['POST'])
def api_forgot_password_reset():
    """Reset password with verification code for mobile app."""
    data = request.get_json(silent=True) or {}
    email = data.get('Email', '').strip()
    code = data.get('Code', '').strip()
    new_pwd = data.get('NewPassword', '').strip()

    if not all([email, code, new_pwd]):
        return jsonify(Success=False, Message=message('auth.all_fields_required'))
    if len(new_pwd) < 6:
        return jsonify(Success=False, Message=message('auth.password_too_short'))

    attempt_key = (request.remote_addr or '-', email.lower())
    retry_after = verification_attempts.retry_after(attempt_key)
    if retry_after:
        return jsonify(Success=False, Message=f'Too many verification attempts. Retry in {retry_after} seconds.'), 429

    vc = VerificationCode.query.filter_by(email=email, code=code, used=False).order_by(
        VerificationCode.created_at.desc()).first()
    if not vc:
        verification_attempts.record_failure(attempt_key)
        return jsonify(Success=False, Message=message('auth.verification_invalid'))
    if vc.is_expired:
        verification_attempts.record_failure(attempt_key)
        return jsonify(Success=False, Message=message('auth.verification_expired'))

    user = User.query.filter_by(email=email, is_deleted=False).first()
    if not user:
        return jsonify(Success=False, Message=message('auth.user_not_found'))

    user.password = hash_password(new_pwd)
    user.update_date_time = datetime.now(timezone.utc)
    vc.used = True
    verification_attempts.clear(attempt_key)
    db.session.commit()

    logger.info(f'Password reset success for [{email}] user=[{user.login_name}]')
    return jsonify(Success=True, Message=message('auth.password_reset_success'))
