# 修改时间：2026-05-26  修改原因：中转设备数据上传模块测试用例
"""
测试 /api/relayIngest/upload 接口：
- 正常数据帧上传
- HMAC 签名验证
- 重放攻击防御
- 时间戳容忍度
- 数据帧解析
"""
import hashlib
import hmac
import time
import uuid
from datetime import datetime, timezone, timedelta

import pytest
from tests.conftest import (
    build_frame, sign_frame, make_relay_body,
    register_and_login, TEST_CONFIG, activate_device
)
from gateway_ingest.service import _is_replay, _recent_signatures

RELAY_SECRET = TEST_CONFIG['RELAY_SHARED_SECRET']


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


class TestRelayIngestUpload:
    """POST /api/relayIngest/upload"""

    def test_ingest_valid_frame_no_device_bound(self, client):
        """Unbound hardware should be rejected."""
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        frame = build_frame(device_code=0x01, unit_code=0x01, integer_value=123, decimal_places=2)
        body = make_relay_body(hw_id, frame)
        r = client.post('/api/relayIngest/upload', json=body)
        assert r.status_code == 400
        data = r.get_json()
        assert not data['Success'], data

    def test_ingest_valid_frame_device_bound(self, client, app):
        """When relay device is bound to a user, ingested data should update stream meta."""
        with app.app_context():
            _, token = register_and_login(client)

        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        # Bind the relay first
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'BoundRelay'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)

        frame = build_frame(device_code=0x02, unit_code=0x03, integer_value=456, decimal_places=1)
        body = make_relay_body(hw_id, frame)
        r = client.post('/api/relayIngest/upload', json=body)
        data = r.get_json()
        assert data['Success'], data

    def test_ingest_multiple_frames_same_device(self, client):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        _, token = register_and_login(client)
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'RelayMulti'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)
        for i in range(5):
            frame = build_frame(integer_value=100 + i, decimal_places=1)
            body = make_relay_body(hw_id, frame)
            r = client.post('/api/relayIngest/upload', json=body)
            assert r.get_json()['Success'], f'frame {i} failed'

    def test_ingest_negative_value(self, client):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        _, token = register_and_login(client)
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'RelayNeg'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)
        frame = build_frame(integer_value=99, decimal_places=2, is_negative=True)
        body = make_relay_body(hw_id, frame)
        r = client.post('/api/relayIngest/upload', json=body)
        assert r.get_json()['Success']

    def test_ingest_zero_value(self, client):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        _, token = register_and_login(client)
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'RelayZero'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)
        frame = build_frame(integer_value=0, decimal_places=0)
        body = make_relay_body(hw_id, frame)
        r = client.post('/api/relayIngest/upload', json=body)
        assert r.get_json()['Success']


class TestRelayIngestSecurity:
    """Security: signature verification, replay protection, timestamp validation."""

    def test_wrong_signature(self, client):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        frame = build_frame()
        body = make_relay_body(hw_id, frame)
        body['Signature'] = 'deadbeefdeadbeef' * 4  # 64 hex chars, but wrong
        r = client.post('/api/relayIngest/upload', json=body)
        data = r.get_json()
        assert r.status_code in (400, 401)
        assert not data['Success']
        assert 'signature' in data.get('Message', '').lower()

    def test_empty_signature(self, client):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        frame = build_frame()
        body = make_relay_body(hw_id, frame)
        body['Signature'] = ''
        r = client.post('/api/relayIngest/upload', json=body)
        data = r.get_json()
        assert not data['Success']

    def test_replay_attack_blocked(self, client):
        """Sending the exact same payload+signature twice should fail with 'replay detected'."""
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        _, token = register_and_login(client)
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'RelayReplay'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)
        frame = build_frame(integer_value=777, decimal_places=1)
        body = make_relay_body(hw_id, frame)
        r1 = client.post('/api/relayIngest/upload', json=body)
        assert r1.get_json()['Success'], 'first upload should succeed'
        r2 = client.post('/api/relayIngest/upload', json=body)
        data2 = r2.get_json()
        # The server should reject the replayed request
        assert not data2['Success'], 'replay should be rejected'
        assert 'replay' in data2.get('Message', '').lower()

    def test_stale_timestamp_rejected(self, client):
        """Timestamps older than the tolerance window (120s) should be rejected."""
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        frame = build_frame()
        # Create a stale timestamp (5 minutes ago)
        stale_ts = (datetime.now(timezone.utc) - timedelta(minutes=5)).strftime('%Y-%m-%dT%H:%M:%SZ')
        sig = sign_frame(RELAY_SECRET, stale_ts, frame)
        body = {
            'HardwareId': hw_id,
            'PayloadHex': frame.hex(),
            'Timestamp': stale_ts,
            'Signature': sig,
        }
        r = client.post('/api/relayIngest/upload', json=body)
        data = r.get_json()
        assert not data['Success']
        assert 'timestamp' in data.get('Message', '').lower()

    def test_future_timestamp_rejected(self, client):
        """Timestamps more than tolerance in the future should be rejected."""
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        frame = build_frame()
        future_ts = (datetime.now(timezone.utc) + timedelta(minutes=5)).strftime('%Y-%m-%dT%H:%M:%SZ')
        sig = sign_frame(RELAY_SECRET, future_ts, frame)
        body = {
            'HardwareId': hw_id,
            'PayloadHex': frame.hex(),
            'Timestamp': future_ts,
            'Signature': sig,
        }
        r = client.post('/api/relayIngest/upload', json=body)
        data = r.get_json()
        assert not data['Success']

    def test_wrong_secret_rejected(self, client):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        frame = build_frame()
        ts = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        wrong_sig = sign_frame('wrong-secret-entirely', ts, frame)
        body = {
            'HardwareId': hw_id,
            'PayloadHex': frame.hex(),
            'Timestamp': ts,
            'Signature': wrong_sig,
        }
        r = client.post('/api/relayIngest/upload', json=body)
        assert not r.get_json()['Success']

    def test_replay_cache_has_capacity_limit(self):
        _recent_signatures.clear()
        assert _is_replay('HW_CACHE', 'sig-1', max_entries=2) is False
        assert _is_replay('HW_CACHE', 'sig-2', max_entries=2) is False
        assert _is_replay('HW_CACHE', 'sig-3', max_entries=2) is False
        assert len(_recent_signatures) == 2
        assert _is_replay('HW_CACHE', 'sig-1', max_entries=2) is False
        assert len(_recent_signatures) == 2


class TestRelayIngestValidation:
    """Input validation: missing fields, malformed data."""

    def test_missing_hardware_id(self, client):
        frame = build_frame()
        ts = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        sig = sign_frame(RELAY_SECRET, ts, frame)
        r = client.post('/api/relayIngest/upload', json={
            'HardwareId': '',
            'PayloadHex': frame.hex(),
            'Timestamp': ts,
            'Signature': sig,
        })
        assert not r.get_json()['Success']

    def test_missing_payload_hex(self, client):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        ts = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        r = client.post('/api/relayIngest/upload', json={
            'HardwareId': hw_id,
            'PayloadHex': '',
            'Timestamp': ts,
            'Signature': 'abc',
        })
        assert not r.get_json()['Success']

    def test_missing_all_fields(self, client):
        r = client.post('/api/relayIngest/upload', json={})
        assert not r.get_json()['Success']

    def test_invalid_hex_payload(self, client):
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        ts = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        # Build signature over garbage bytes
        garbage = b'\xff\x00\xab'
        sig = sign_frame(RELAY_SECRET, ts, garbage)
        r = client.post('/api/relayIngest/upload', json={
            'HardwareId': hw_id,
            'PayloadHex': 'ZZZZZZ',   # invalid hex
            'Timestamp': ts,
            'Signature': sig,
        })
        # Should fail at validation or parse stage
        data = r.get_json()
        assert not data['Success']

    def test_invalid_frame_length_rejected_even_when_device_bound(self, client):
        # 修改时间：2026-05-31  修改原因：补充协议严格校验用例，非11字节帧应被拒绝
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        _, token = register_and_login(client)
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'RelayBadLen'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)

        bad_frame = bytes([0x10, 0x08, 0x01, 0x01, 0x00])  # 5 bytes only
        body = make_relay_body(hw_id, bad_frame)
        r = client.post('/api/relayIngest/upload', json=body)
        data = r.get_json() or {}
        assert r.status_code == 400
        assert not data.get('Success')
        assert 'invalid relay frame' in (data.get('Message') or '').lower()

    def test_checksum_mismatch_rejected_even_when_device_bound(self, client):
        # 修改时间：2026-05-31  修改原因：补充协议严格校验用例，校验和错误帧应被拒绝
        hw_id = f'HW_{uuid.uuid4().hex[:8]}'
        _, token = register_and_login(client)
        r_bind = client.post('/api/deviceRegistry/bindRelay',
                             json={'HardwareId': hw_id, 'Name': 'RelayBadChecksum'},
                             headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)

        frame = bytearray(build_frame(integer_value=321, decimal_places=2))
        frame[-1] = (frame[-1] + 1) & 0xFF  # break checksum
        body = make_relay_body(hw_id, bytes(frame))
        r = client.post('/api/relayIngest/upload', json=body)
        data = r.get_json() or {}
        assert r.status_code == 400
        assert not data.get('Success')
        assert 'invalid relay frame' in (data.get('Message') or '').lower()
