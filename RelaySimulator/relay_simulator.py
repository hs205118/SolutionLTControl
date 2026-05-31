"""
Relay Device Simulator
Reads 11-byte protocol frames from a virtual serial port and forwards them
to the Flask gateway server via HTTP POST with HMAC-SHA256 authentication.
"""

import argparse
import hashlib
import hmac
import json
import random
import sys
import time
from datetime import datetime, timezone

import serial
import requests


FRAME_LENGTH = 11
HEADER_BYTE_0 = 0x10
HEADER_BYTE_1 = 0x08


def compute_signature(secret: str, timestamp: str, payload_bytes: bytes) -> str:
    mac = hmac.new(secret.encode('utf-8'), digestmod=hashlib.sha256)
    mac.update(timestamp.encode('utf-8'))
    mac.update(b'.')
    mac.update(payload_bytes)
    return mac.hexdigest().lower()


def validate_frame(frame: bytes) -> bool:
    if len(frame) != FRAME_LENGTH:
        return False
    if frame[0] != HEADER_BYTE_0 or frame[1] != HEADER_BYTE_1:
        return False
    checksum = sum(frame[1:10]) & 0xFF
    return checksum == frame[10]


def build_frame(device_code: int = 0x01, unit_code: int = 0x01,
                integer_value: int = 123, decimal_places: int = 2,
                is_negative: bool = False) -> bytes:
    """Build a valid 11-byte frame for synthetic mode."""
    digits = []
    v = max(0, int(integer_value))
    for _ in range(5):
        digits.append(v % 10)
        v //= 10
    digits.reverse()

    flag = int(decimal_places) % 5
    if is_negative:
        flag += 5

    frame = bytearray([
        HEADER_BYTE_0,
        HEADER_BYTE_1,
        device_code & 0xFF,
        unit_code & 0xFF,
        *digits,
        flag,
    ])
    checksum = sum(frame[1:10]) & 0xFF
    frame.append(checksum)
    return bytes(frame)


def forward_to_server(server_url: str, hardware_id: str, secret: str,
                      frame: bytes, verbose: bool):
    payload_hex = frame.hex()
    timestamp = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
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
        print(f"     Payload: {payload_hex}")
        print(f"     Timestamp: {timestamp}")

    try:
        resp = requests.post(url, json=body, timeout=10)
        if verbose:
            print(f"[RSP] {resp.status_code} {resp.text.strip()}")
        return resp.status_code, resp.text
    except requests.RequestException as e:
        print(f"[ERR] HTTP request failed: {e}")
        return None, str(e)


def read_loop(ser: serial.Serial, server_url: str, hardware_id: str,
              secret: str, verbose: bool) -> None:
    buf = bytearray()

    while True:
        data = ser.read(ser.in_waiting or 1)
        if not data:
            continue
        buf.extend(data)

        while len(buf) >= FRAME_LENGTH:
            if buf[0] != HEADER_BYTE_0:
                if verbose:
                    print(f"[DROP] byte 0x{buf[0]:02x} (expected 0x{HEADER_BYTE_0:02x})")
                del buf[0]
                continue

            if buf[1] != HEADER_BYTE_1:
                if verbose:
                    print(f"[DROP] byte 0x{buf[0]:02x} (header byte 1 mismatch)")
                del buf[0]
                continue

            frame = bytes(buf[:FRAME_LENGTH])
            checksum = sum(frame[1:10]) & 0xFF
            if checksum != frame[10]:
                if verbose:
                    print(f"[DROP] checksum fail: computed 0x{checksum:02x}, got 0x{frame[10]:02x}")
                del buf[0]
                continue

            del buf[:FRAME_LENGTH]

            if verbose:
                print(f"[RX] Valid frame: {frame.hex()}")

            forward_to_server(server_url, hardware_id, secret, frame, verbose)


def synthetic_loop(server_url: str, hardware_id: str, secret: str,
                   duration_sec: int, interval_ms: int,
                   min_integer: int, max_integer: int,
                   decimal_places: int,
                   random_sign: bool,
                   verbose: bool):
    # 修改时间：2026-05-31  修改原因：新增进程级压测模式，无需串口即可持续发送有效协议帧并输出吞吐/丢包统计
    start_ts = time.time()
    end_ts = start_ts + max(1, int(duration_sec))
    sleep_sec = max(0, int(interval_ms)) / 1000.0

    stats = {
        'mode': 'synthetic',
        'hardware_id': hardware_id,
        'server': server_url,
        'start_time_utc': datetime.now(timezone.utc).isoformat(),
        'duration_sec': int(duration_sec),
        'interval_ms': int(interval_ms),
        'sent_total': 0,
        'http_ok': 0,
        'app_success': 0,
        'http_fail': 0,
        'network_fail': 0,
        'status_histogram': {},
        'last_error': '',
    }

    frame_index = 0
    while time.time() < end_ts:
        frame_index += 1
        value = random.randint(int(min_integer), int(max_integer))
        is_negative = random_sign and bool(random.getrandbits(1))
        frame = build_frame(
            device_code=0x01,
            unit_code=0x01,
            integer_value=value,
            decimal_places=decimal_places,
            is_negative=is_negative,
        )

        status_code, text = forward_to_server(
            server_url=server_url,
            hardware_id=hardware_id,
            secret=secret,
            frame=frame,
            verbose=verbose,
        )

        stats['sent_total'] += 1
        if status_code is None:
            stats['network_fail'] += 1
            stats['last_error'] = text or 'network error'
        else:
            k = str(status_code)
            stats['status_histogram'][k] = stats['status_histogram'].get(k, 0) + 1
            if 200 <= status_code < 300:
                stats['http_ok'] += 1
                try:
                    payload = json.loads(text)
                    if bool(payload.get('Success')):
                        stats['app_success'] += 1
                    else:
                        stats['last_error'] = payload.get('Message', '')
                except Exception:
                    stats['last_error'] = 'response json parse failed'
            else:
                stats['http_fail'] += 1
                stats['last_error'] = text

        if sleep_sec > 0:
            time.sleep(sleep_sec)

    elapsed = max(0.001, time.time() - start_ts)
    stats['elapsed_sec'] = round(elapsed, 3)
    stats['throughput_fps'] = round(stats['sent_total'] / elapsed, 3)
    stats['loss_packets'] = stats['sent_total'] - stats['app_success']
    stats['loss_rate_pct'] = round((stats['loss_packets'] / stats['sent_total']) * 100, 3) if stats['sent_total'] else 0.0
    stats['end_time_utc'] = datetime.now(timezone.utc).isoformat()

    print('\n=== Synthetic Stress Summary ===')
    print(f"sent_total={stats['sent_total']}  app_success={stats['app_success']}  http_ok={stats['http_ok']}")
    print(f"http_fail={stats['http_fail']}  network_fail={stats['network_fail']}  loss_packets={stats['loss_packets']}")
    print(f"elapsed_sec={stats['elapsed_sec']}  throughput_fps={stats['throughput_fps']}  loss_rate_pct={stats['loss_rate_pct']}")
    print(f"status_histogram={stats['status_histogram']}")
    if stats['last_error']:
        print(f"last_error={stats['last_error']}")

    # 方便外层脚本稳定抓取
    print('SUMMARY_JSON:' + json.dumps(stats, ensure_ascii=False))
    return stats


def main():
    parser = argparse.ArgumentParser(description='Relay Device Simulator')
    parser.add_argument('--mode', choices=['serial', 'synthetic'], default='serial',
                        help='Run mode: serial (default) or synthetic stress mode')
    parser.add_argument('--port', default='COM4', help='Serial port (default: COM4)')
    parser.add_argument('--baud', type=int, default=9600, help='Baud rate (default: 9600)')
    parser.add_argument('--server', default='http://localhost:6688', help='Server URL')
    parser.add_argument('--hardware-id', default='SIM-RELAY-001', help='Device hardware ID / IMEI')
    parser.add_argument('--secret', default='replace-this-relay-secret',
                        help='HMAC shared secret (must match server RELAY_SHARED_SECRET)')
    parser.add_argument('--duration-sec', type=int, default=60,
                        help='Synthetic mode duration in seconds (default: 60)')
    parser.add_argument('--interval-ms', type=int, default=50,
                        help='Synthetic mode send interval in milliseconds (default: 50)')
    parser.add_argument('--min-integer', type=int, default=100,
                        help='Synthetic mode min integer value before decimal shift (default: 100)')
    parser.add_argument('--max-integer', type=int, default=9999,
                        help='Synthetic mode max integer value before decimal shift (default: 9999)')
    parser.add_argument('--decimal-places', type=int, default=2,
                        help='Synthetic mode decimal places encoded in packet flag (default: 2)')
    parser.add_argument('--random-sign', action='store_true',
                        help='Synthetic mode random negative/positive values')
    parser.add_argument('--verbose', action='store_true', help='Print detailed logs')
    args = parser.parse_args()

    print(f"Relay Simulator starting...")
    print(f"  Mode: {args.mode}")
    print(f"  Port: {args.port} @ {args.baud} baud")
    print(f"  Server: {args.server}")
    print(f"  Hardware ID: {args.hardware_id}")
    print()

    if args.mode == 'synthetic':
        synthetic_loop(
            server_url=args.server,
            hardware_id=args.hardware_id,
            secret=args.secret,
            duration_sec=args.duration_sec,
            interval_ms=args.interval_ms,
            min_integer=args.min_integer,
            max_integer=args.max_integer,
            decimal_places=args.decimal_places,
            random_sign=args.random_sign,
            verbose=args.verbose,
        )
        return

    while True:
        try:
            ser = serial.Serial(
                port=args.port,
                baudrate=args.baud,
                bytesize=serial.EIGHTBITS,
                parity=serial.PARITY_NONE,
                stopbits=serial.STOPBITS_ONE,
                timeout=1,
            )
            print(f"[OK] Serial port {args.port} opened")
            read_loop(ser, args.server, args.hardware_id, args.secret, args.verbose)
        except serial.SerialException as e:
            print(f"[ERR] Serial error: {e}")
            print("      Retrying in 3 seconds...")
            time.sleep(3)
        except KeyboardInterrupt:
            print("\n[EXIT] Shutting down.")
            sys.exit(0)


if __name__ == '__main__':
    main()
