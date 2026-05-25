"""
Relay Device Simulator
Reads 11-byte protocol frames from a virtual serial port and forwards them
to the Flask gateway server via HTTP POST with HMAC-SHA256 authentication.
"""

import argparse
import hashlib
import hmac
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


def forward_to_server(server_url: str, hardware_id: str, secret: str,
                      frame: bytes, verbose: bool) -> None:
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
        print(f"[RSP] {resp.status_code} {resp.text.strip()}")
    except requests.RequestException as e:
        print(f"[ERR] HTTP request failed: {e}")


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


def main():
    parser = argparse.ArgumentParser(description='Relay Device Simulator')
    parser.add_argument('--port', default='COM4', help='Serial port (default: COM4)')
    parser.add_argument('--baud', type=int, default=9600, help='Baud rate (default: 9600)')
    parser.add_argument('--server', default='http://localhost:6688', help='Server URL')
    parser.add_argument('--hardware-id', default='SIM-RELAY-001', help='Device hardware ID / IMEI')
    parser.add_argument('--secret', default='replace-this-relay-secret',
                        help='HMAC shared secret (must match server RELAY_SHARED_SECRET)')
    parser.add_argument('--verbose', action='store_true', help='Print detailed logs')
    args = parser.parse_args()

    print(f"Relay Simulator starting...")
    print(f"  Port: {args.port} @ {args.baud} baud")
    print(f"  Server: {args.server}")
    print(f"  Hardware ID: {args.hardware_id}")
    print()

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
