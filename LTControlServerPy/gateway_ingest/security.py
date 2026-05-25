import hashlib
import hmac


def verify_signature(payload: bytes, timestamp: str, signature: str, secret: str) -> bool:
    if not secret:
        return False
    mac = hmac.new(secret.encode('utf-8'), digestmod=hashlib.sha256)
    mac.update(timestamp.encode('utf-8'))
    mac.update(b'.')
    mac.update(payload)
    expected = mac.hexdigest().lower()
    return hmac.compare_digest(expected, (signature or '').lower())

