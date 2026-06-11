#!/usr/bin/env python3
"""
MeterHelper relay simulator.

It can either read 11-byte LT frames from a serial port or send one generated
test frame directly to the relay ingest API. The one-shot mode is useful for
verifying that a bound AIR780EP device can reach meterhelper.cn.
"""

from __future__ import annotations

import argparse
import hashlib
import hmac
import json
import sys
import time
from dataclasses import dataclass
from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from typing import Any
from urllib import error, request

FRAME_LENGTH = 11
HEADER_BYTE_0 = 0x10
HEADER_BYTE_1 = 0x08
DEFAULT_SERVER = "https://meterhelper.cn"
DEFAULT_HARDWARE_ID = "AIR780EP_HANSEN_001"
DEFAULT_SECRET = "LTControlRelaySecret2026"


@dataclass(frozen=True)
class UploadResult:
    status_code: int
    body_text: str
    body_json: dict[str, Any] | None

    @property
    def success(self) -> bool:
        return (
            200 <= self.status_code < 300
            and isinstance(self.body_json, dict)
            and self.body_json.get("Success") is True
        )


def build_frame(
    device_code: int = 1,
    unit_code: int = 1,
    value: str = "26.37",
    decimal_places: int = 2,
) -> bytes:
    amount = Decimal(value)
    if decimal_places < 0 or decimal_places > 4:
        raise ValueError("decimal_places must be between 0 and 4")

    scale = Decimal(10) ** decimal_places
    integer_value = int((abs(amount) * scale).quantize(Decimal("1"), rounding=ROUND_HALF_UP))
    if integer_value > 99999:
        raise ValueError("value is too large for the 5-digit LT frame")

    digits = [int(ch) for ch in f"{integer_value:05d}"]
    flag = decimal_places + (5 if amount < 0 else 0)
    frame = bytearray(
        [
            HEADER_BYTE_0,
            HEADER_BYTE_1,
            device_code & 0xFF,
            unit_code & 0xFF,
            *digits,
            flag,
        ]
    )
    frame.append(sum(frame[1:10]) & 0xFF)
    return bytes(frame)


def validate_frame(frame: bytes) -> bool:
    if len(frame) != FRAME_LENGTH:
        return False
    if frame[0] != HEADER_BYTE_0 or frame[1] != HEADER_BYTE_1:
        return False
    return (sum(frame[1:10]) & 0xFF) == frame[10]


def compute_signature(secret: str, timestamp: str, payload_bytes: bytes) -> str:
    mac = hmac.new(secret.encode("utf-8"), digestmod=hashlib.sha256)
    mac.update(timestamp.encode("utf-8"))
    mac.update(b".")
    mac.update(payload_bytes)
    return mac.hexdigest().lower()


def _json_post(url: str, body: dict[str, Any], timeout: int = 10) -> UploadResult:
    payload = json.dumps(body).encode("utf-8")
    req = request.Request(
        url,
        data=payload,
        headers={"Content-Type": "application/json", "Accept": "application/json"},
        method="POST",
    )
    try:
        with request.urlopen(req, timeout=timeout) as resp:
            text = resp.read().decode("utf-8", errors="replace").strip()
            return UploadResult(resp.status, text, _decode_json(text))
    except error.HTTPError as exc:
        text = exc.read().decode("utf-8", errors="replace").strip()
        return UploadResult(exc.code, text, _decode_json(text))
    except Exception as exc:
        return UploadResult(0, str(exc), None)


def _json_get(url: str, timeout: int = 10) -> dict[str, Any] | None:
    req = request.Request(url, headers={"Accept": "application/json"}, method="GET")
    try:
        with request.urlopen(req, timeout=timeout) as resp:
            return _decode_json(resp.read().decode("utf-8", errors="replace"))
    except Exception:
        return None


def _decode_json(text: str) -> dict[str, Any] | None:
    try:
        decoded = json.loads(text)
    except json.JSONDecodeError:
        return None
    return decoded if isinstance(decoded, dict) else None


def forward_to_server(
    server_url: str,
    hardware_id: str,
    secret: str,
    frame: bytes,
    verbose: bool = False,
) -> UploadResult:
    timestamp = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    payload_hex = frame.hex()
    signature = compute_signature(secret, timestamp, frame)
    body = {
        "HardwareId": hardware_id,
        "PayloadHex": payload_hex,
        "Timestamp": timestamp,
        "Signature": signature,
    }
    url = f"{server_url.rstrip('/')}/api/relayIngest/upload"
    if verbose:
        print(f"[TX] POST {url}")
        print(f"     HardwareId: {hardware_id}")
        print(f"     PayloadHex: {payload_hex}")
        print(f"     Timestamp: {timestamp}")

    result = _json_post(url, body)
    print(f"[RSP] {result.status_code} {result.body_text}")
    return result


def verify_latest(server_url: str, hardware_id: str, payload_hex: str, limit: int = 50) -> bool:
    url = f"{server_url.rstrip('/')}/api/dashboard/latest?limit={limit}"
    data = _json_get(url)
    rows = (((data or {}).get("Data") or {}).get("rows") or [])
    for row in rows:
        if row.get("hardwareId") == hardware_id and row.get("payloadHex") == payload_hex:
            print("[OK] latest dashboard row found")
            print(
                "     "
                f"businessDeviceId={row.get('businessDeviceId')} "
                f"showValue={row.get('showValue')} "
                f"deviceCode={row.get('deviceCode')} "
                f"unitCode={row.get('unitCode')}"
            )
            return True
    print("[ERR] upload succeeded but matching row was not found in /api/dashboard/latest")
    return False


def read_loop(port: str, baud: int, server_url: str, hardware_id: str, secret: str, verbose: bool) -> None:
    try:
        import serial
    except ImportError:
        print("[ERR] pyserial is required for serial mode: pip install pyserial")
        sys.exit(2)

    buf = bytearray()
    while True:
        try:
            with serial.Serial(port=port, baudrate=baud, timeout=1) as ser:
                print(f"[OK] serial port {port} opened @ {baud}")
                while True:
                    data = ser.read(ser.in_waiting or 1)
                    if not data:
                        continue
                    buf.extend(data)
                    while len(buf) >= FRAME_LENGTH:
                        if buf[0] != HEADER_BYTE_0 or buf[1] != HEADER_BYTE_1:
                            if verbose:
                                print(f"[DROP] byte 0x{buf[0]:02x}")
                            del buf[0]
                            continue
                        frame = bytes(buf[:FRAME_LENGTH])
                        if not validate_frame(frame):
                            if verbose:
                                print(f"[DROP] checksum failed: {frame.hex()}")
                            del buf[0]
                            continue
                        del buf[:FRAME_LENGTH]
                        if verbose:
                            print(f"[RX] {frame.hex()}")
                        forward_to_server(server_url, hardware_id, secret, frame, verbose)
        except KeyboardInterrupt:
            print("\n[EXIT] shutting down")
            return
        except Exception as exc:
            print(f"[ERR] serial mode failed: {exc}")
            print("      retrying in 3 seconds...")
            time.sleep(3)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="MeterHelper relay simulator")
    parser.add_argument("--server", default=DEFAULT_SERVER, help=f"server URL (default: {DEFAULT_SERVER})")
    parser.add_argument("--hardware-id", default=DEFAULT_HARDWARE_ID, help="relay hardware ID")
    parser.add_argument("--secret", default=DEFAULT_SECRET, help="HMAC shared secret")
    parser.add_argument("--payload-hex", default="", help="send this 11-byte frame and exit")
    parser.add_argument("--value", default="26.37", help="value for generated one-shot frame")
    parser.add_argument("--decimal-places", type=int, default=2, help="decimal places for generated frame")
    parser.add_argument("--device-code", type=int, default=1, help="measurement device code")
    parser.add_argument("--unit-code", type=int, default=1, help="measurement unit code")
    parser.add_argument("--send-once", action="store_true", help="send one generated frame and exit")
    parser.add_argument("--verify-latest", action="store_true", help="verify the packet appears in dashboard/latest")
    parser.add_argument("--port", default="", help="serial port for continuous mode")
    parser.add_argument("--baud", type=int, default=9600, help="serial baud rate")
    parser.add_argument("--verbose", action="store_true", help="print request details")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    try:
        if args.payload_hex:
            frame = bytes.fromhex(args.payload_hex.strip())
        elif args.send_once or not args.port:
            frame = build_frame(args.device_code, args.unit_code, args.value, args.decimal_places)
        else:
            print(f"Relay simulator listening on {args.port}; server={args.server}; hardware={args.hardware_id}")
            read_loop(args.port, args.baud, args.server, args.hardware_id, args.secret, args.verbose)
            return 0
    except (ValueError, InvalidOperation) as exc:
        print(f"[ERR] invalid frame options: {exc}")
        return 2

    if not validate_frame(frame):
        print("[ERR] frame is not a valid 11-byte LT frame")
        return 2

    result = forward_to_server(args.server, args.hardware_id, args.secret, frame, args.verbose)
    if not result.success:
        return 1
    if args.verify_latest and not verify_latest(args.server, args.hardware_id, frame.hex()):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
