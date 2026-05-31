# 修改时间：2026-05-31  修改原因：支付敏感字段静态加密存储（商户私钥/APIv3Key）
import base64
import hashlib
import os
from cryptography.hazmat.primitives.ciphers.aead import AESGCM


_ENC_PREFIX = 'enc:v1:'


def _derive_key(key_seed: str) -> bytes:
    return hashlib.sha256((key_seed or '').encode('utf-8')).digest()


def encrypt_sensitive_text(plaintext: str, key_seed: str) -> str:
    text = (plaintext or '').strip()
    if not text:
        return ''
    if text.startswith(_ENC_PREFIX):
        return text
    key = _derive_key(key_seed)
    aesgcm = AESGCM(key)
    nonce = os.urandom(12)
    ciphertext = aesgcm.encrypt(nonce, text.encode('utf-8'), None)
    token = base64.b64encode(nonce + ciphertext).decode('utf-8')
    return f'{_ENC_PREFIX}{token}'


def decrypt_sensitive_text(value: str, key_seed: str) -> str:
    raw = (value or '').strip()
    if not raw:
        return ''
    if not raw.startswith(_ENC_PREFIX):
        return raw
    token = raw[len(_ENC_PREFIX):]
    payload = base64.b64decode(token)
    nonce = payload[:12]
    ciphertext = payload[12:]
    key = _derive_key(key_seed)
    aesgcm = AESGCM(key)
    plain = aesgcm.decrypt(nonce, ciphertext, None)
    return plain.decode('utf-8')
