import hashlib
import jwt
import threading
from datetime import datetime, timedelta, timezone
from functools import wraps
from flask import request, jsonify, g, current_app


def md5_hash(text):
    return hashlib.md5(text.encode('utf-8')).hexdigest()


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


def decode_jwt(token):
    cfg = current_app.config
    return jwt.decode(
        token,
        cfg['JWT_SECRET_KEY'],
        algorithms=['HS256'],
        issuer=cfg['JWT_ISSUER'],
        audience=cfg['JWT_AUDIENCE'],
    )


def jwt_required(f):
    @wraps(f)
    def decorated(*args, **kwargs):
        token = None
        auth = request.headers.get('Authorization', '')
        if auth.startswith('Bearer '):
            token = auth[7:]
        if not token:
            token = request.args.get('token')
        if not token:
            return jsonify(Success=False, Message='Missing or invalid token'), 401
        try:
            payload = decode_jwt(token)
            g.jwt_user_id = int(payload['sub'])
            g.jwt_user_name = payload.get('name', '')
            g.jwt_user_code = payload.get('code', '')
        except jwt.ExpiredSignatureError:
            return jsonify(Success=False, Message='Token expired'), 401
        except Exception:
            return jsonify(Success=False, Message='Invalid token'), 401
        return f(*args, **kwargs)
    return decorated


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
