from flask import Blueprint, request, jsonify
from extensions import db
from models.user import User, UserRole
from utils import md5_hash, generate_jwt, decode_jwt, jwt_required

auth_bp = Blueprint('auth', __name__)


@auth_bp.route('/login', methods=['POST'])
def login():
    data = request.get_json(silent=True) or {}
    user_code = data.get('UserCode', '').strip()
    user_pwd = data.get('UserPwd', '').strip()
    if not user_code or not user_pwd:
        return jsonify(Success=False, Message='用户名和密码不能为空')

    user = User.query.filter_by(login_name=user_code, is_deleted=False).first()
    if not user:
        return jsonify(Success=False, Message='用户不存在')
    if user.status == 3:
        return jsonify(Success=False, Message='用户已被禁用')
    if user.status == 1:
        return jsonify(Success=False, Message='用户未激活')

    pwd_hash = md5_hash(user_pwd)
    if user.password != pwd_hash:
        return jsonify(Success=False, Message='密码错误')

    token = generate_jwt(user.id, user.real_name, user.login_name)
    return jsonify(
        Success=True,
        Message='登录成功',
        UserName=user.real_name,
        Token=token,
    )


@auth_bp.route('/authToken', methods=['GET'])
def auth_token():
    from flask import g
    auth = request.headers.get('Authorization', '')
    if not auth.startswith('Bearer '):
        return jsonify(Success=False, Message='Missing token')
    token = auth[7:]
    try:
        payload = decode_jwt(token)
        return jsonify(
            Success=True,
            Message='Token valid',
            UserId=payload['sub'],
            UserName=payload.get('name', ''),
            UserCode=payload.get('code', ''),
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

    if not all([user_code, user_name, email, user_pwd]):
        return jsonify(Success=False, Message='所有字段都必须填写')

    existing = User.query.filter_by(login_name=user_code).first()
    if existing:
        return jsonify(Success=False, Message='用户名已存在')

    existing_email = User.query.filter_by(email=email, is_deleted=False).first()
    if existing_email:
        return jsonify(Success=False, Message='该邮箱已被注册')

    user = User(
        login_name=user_code,
        real_name=user_name,
        email=email,
        password=md5_hash(user_pwd),
        status=2,
    )
    db.session.add(user)
    db.session.flush()

    user_role = UserRole(user_id=user.id, role_id=2)
    db.session.add(user_role)
    db.session.commit()

    return jsonify(Success=True, Message='注册成功')
