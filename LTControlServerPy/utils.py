import hashlib
import jwt
import threading
from datetime import datetime, timedelta, timezone
from functools import wraps
from flask import request, jsonify, g, current_app
from werkzeug.security import check_password_hash, generate_password_hash


def md5_hash(text):
    return hashlib.md5(text.encode('utf-8')).hexdigest()


def hash_password(text):
    return generate_password_hash(text, method='pbkdf2:sha256')


def verify_password(stored_password, plain_password):
    stored = stored_password or ''
    if stored.startswith(('pbkdf2:sha256:', 'scrypt:')):
        return check_password_hash(stored, plain_password)
    return md5_hash(plain_password) == stored


def needs_password_upgrade(stored_password):
    stored = stored_password or ''
    return not stored.startswith(('pbkdf2:sha256:', 'scrypt:'))


def generate_jwt(user_id, user_name, user_code):
    cfg = current_app.config
    payload = {
        'sub': str(user_id),
        'name': user_name,
        'code': user_code,
        'iss': cfg['JWT_ISSUER'],
        'aud': cfg['JWT_AUDIENCE'],
        'exp': datetime.now(timezone.utc) + timedelta(minutes=cfg['JWT_EXPIRY_MINUTES']),
        'iat': datetime.now(timezone.utc),
    }
    return jwt.encode(payload, cfg['JWT_SECRET_KEY'], algorithm='HS256')


def decode_jwt(token, verify_exp=True):
    cfg = current_app.config
    return jwt.decode(
        token,
        cfg['JWT_SECRET_KEY'],
        algorithms=['HS256'],
        issuer=cfg['JWT_ISSUER'],
        audience=cfg['JWT_AUDIENCE'],
        options={'verify_exp': verify_exp},
    )


def jwt_required(f):
    @wraps(f)
    def decorated(*args, **kwargs):
        token = None
        auth = request.headers.get('Authorization', '')
        if auth.startswith('Bearer '):
            token = auth[7:]
        if not token:
            return jsonify(Success=False, Message='Missing or invalid token'), 401
        try:
            payload = decode_jwt(token)
            from models.user import User

            user = User.query.filter_by(id=int(payload['sub']), is_deleted=False).first()
            if not user or user.status != 2:
                return jsonify(Success=False, Message='Invalid token'), 401
            g.jwt_user_id = user.id
            g.jwt_user_name = user.real_name
            g.jwt_user_code = user.login_name
        except jwt.ExpiredSignatureError:
            return jsonify(Success=False, Message='Token expired'), 401
        except Exception:
            return jsonify(Success=False, Message='Invalid token'), 401
        return f(*args, **kwargs)
    return decorated


def get_optional_jwt_user():
    auth = request.headers.get('Authorization', '')
    if not auth.startswith('Bearer '):
        return None
    token = auth[7:]
    if not token:
        return None
    try:
        payload = decode_jwt(token)
        from models.user import User

        user = User.query.filter_by(id=int(payload['sub']), is_deleted=False).first()
        if not user or user.status != 2:
            return None
        return user
    except Exception:
        return None


_timestamp_lock = threading.Lock()
_last_timestamp = None


def get_monotonic_timestamp():
    global _last_timestamp
    with _timestamp_lock:
        now = datetime.now(timezone.utc)
        if _last_timestamp is not None and now <= _last_timestamp:
            now = _last_timestamp + timedelta(milliseconds=1)
        _last_timestamp = now
        return now
