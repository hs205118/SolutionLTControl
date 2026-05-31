# 修改时间：2026-05-31  修改原因：新增进程级联调压测脚本，自动启动服务、激活会员并输出吞吐/丢包报告
"""
Relay E2E Stress Runner

Workflow:
1) Optionally start LTControlServerPy/run.py
2) Register/login a fresh user
3) Bind relay hardware to user
4) Verify membership gate blocks sync before activation
5) Admin grants membership for the test user
6) Run RelaySimulator in synthetic mode for N seconds
7) Collect throughput/loss stats and server-side ingest stats
8) Write JSON + Markdown report under logs/stress_reports/
"""

from __future__ import annotations

import argparse
import hashlib
import hmac
import json
import os
import subprocess
import sys
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import requests


def _now_utc() -> str:
    return datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')


def _compute_signature(secret: str, timestamp: str, payload: bytes) -> str:
    mac = hmac.new(secret.encode('utf-8'), digestmod=hashlib.sha256)
    mac.update(timestamp.encode('utf-8'))
    mac.update(b'.')
    mac.update(payload)
    return mac.hexdigest().lower()


def _build_frame(integer_value: int = 1234, decimal_places: int = 2) -> bytes:
    digits = []
    v = max(0, int(integer_value))
    for _ in range(5):
        digits.append(v % 10)
        v //= 10
    digits.reverse()

    flag = int(decimal_places) % 5
    frame = bytearray([0x10, 0x08, 0x01, 0x01, *digits, flag])
    frame.append(sum(frame[1:10]) & 0xFF)
    return bytes(frame)


def _ensure_server_ready(server: str, timeout_sec: int = 45):
    start = time.time()
    last_error = ''
    while time.time() - start < timeout_sec:
        try:
            r = requests.get(f'{server.rstrip("/")}/api/dashboard/latest?limit=1', timeout=3)
            if r.status_code in (200, 400):
                return
            last_error = f'status={r.status_code}'
        except Exception as exc:  # noqa: BLE001
            last_error = str(exc)
        time.sleep(1)
    raise RuntimeError(f'server not ready in {timeout_sec}s, last_error={last_error}')


def _api_post_json(url: str, body: dict[str, Any], headers: dict[str, str] | None = None, session: requests.Session | None = None):
    client = session or requests
    r = client.post(url, json=body, headers=headers or {}, timeout=15)
    try:
        payload = r.json()
    except Exception:  # noqa: BLE001
        payload = {'raw': r.text}
    return r.status_code, payload


def _api_get_json(url: str, headers: dict[str, str] | None = None, session: requests.Session | None = None):
    client = session or requests
    r = client.get(url, headers=headers or {}, timeout=15)
    try:
        payload = r.json()
    except Exception:  # noqa: BLE001
        payload = {'raw': r.text}
    return r.status_code, payload


def _write_report(base_dir: Path, report: dict[str, Any]) -> tuple[Path, Path]:
    out_dir = base_dir / 'logs' / 'stress_reports'
    out_dir.mkdir(parents=True, exist_ok=True)

    ts = datetime.now(timezone.utc).strftime('%Y%m%d_%H%M%S')
    json_path = out_dir / f'relay_e2e_stress_{ts}.json'
    md_path = out_dir / f'relay_e2e_stress_{ts}.md'

    json_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')

    sim = report.get('simulator', {})
    server_data = report.get('server_validation', {})
    precheck = report.get('membership_gate_precheck', {})

    md = f"""# Relay E2E Stress Report

- Run Time (UTC): {report.get('run_time_utc')}
- Server: {report.get('server')}
- Hardware ID: {report.get('hardware_id')}
- BusinessDeviceId: {report.get('business_device_id')}
- Duration (sec): {report.get('duration_sec')}
- Interval (ms): {report.get('interval_ms')}

## Membership Gate Precheck

- HTTP Status: {precheck.get('status_code')}
- Success: {precheck.get('success')}
- Message: {precheck.get('message')}

## Simulator Stats

- Sent Total: {sim.get('sent_total')}
- App Success: {sim.get('app_success')}
- HTTP OK: {sim.get('http_ok')}
- HTTP Fail: {sim.get('http_fail')}
- Network Fail: {sim.get('network_fail')}
- Throughput (fps): {sim.get('throughput_fps')}
- Loss Packets: {sim.get('loss_packets')}
- Loss Rate (%): {sim.get('loss_rate_pct')}
- Status Histogram: {sim.get('status_histogram')}

## Server Validation

- Measurement TotalCount: {server_data.get('measurement_total_count')}
- Device TotalPackets: {server_data.get('device_total_packets')}
- LastDataTime: {server_data.get('device_last_data_time')}

## Verdict

- PASS: {report.get('pass')}
- Notes: {report.get('notes')}
"""
    md_path.write_text(md, encoding='utf-8')
    return json_path, md_path


def main():
    parser = argparse.ArgumentParser(description='Run process-level relay E2E stress test')
    parser.add_argument('--server', default='http://127.0.0.1:6688', help='Server base URL')
    parser.add_argument('--duration-sec', type=int, default=60, help='Stress duration in seconds (60-300 recommended)')
    parser.add_argument('--interval-ms', type=int, default=20, help='Send interval in ms')
    parser.add_argument('--secret', default='replace-this-relay-secret', help='Relay shared secret')
    parser.add_argument('--start-server', action='store_true', help='Start run.py automatically before stress test')
    parser.add_argument('--python', default=sys.executable, help='Python executable path')
    args = parser.parse_args()

    root_dir = Path(__file__).resolve().parents[1]
    relay_simulator = root_dir.parent / 'RelaySimulator' / 'relay_simulator.py'
    run_py = root_dir / 'run.py'

    if not relay_simulator.exists():
        raise FileNotFoundError(f'Relay simulator not found: {relay_simulator}')
    if not run_py.exists():
        raise FileNotFoundError(f'run.py not found: {run_py}')

    server_proc: subprocess.Popen[str] | None = None
    try:
        if args.start_server:
            print('[STEP] Starting LTControlServerPy run.py ...')
            server_proc = subprocess.Popen(
                [args.python, str(run_py)],
                cwd=str(root_dir),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                text=True,
                env=os.environ.copy(),
            )

        print('[STEP] Waiting server readiness ...')
        _ensure_server_ready(args.server)

        print('[STEP] Register + login test user ...')
        user_code = f'stress_{uuid.uuid4().hex[:8]}'
        reg_status, reg_data = _api_post_json(
            f'{args.server}/api/auth/register',
            {
                'UserCode': user_code,
                'UserName': user_code,
                'Email': f'{user_code}@example.com',
                'UserPwd': 'TestPass1234!',
            },
        )
        if reg_status != 200 or not reg_data.get('Success'):
            raise RuntimeError(f'register failed: status={reg_status}, data={reg_data}')

        login_status, login_data = _api_post_json(
            f'{args.server}/api/auth/login',
            {'UserCode': user_code, 'UserPwd': 'TestPass1234!'},
        )
        if login_status != 200 or not login_data.get('Success'):
            raise RuntimeError(f'login failed: status={login_status}, data={login_data}')
        token = login_data['Token']
        auth_headers = {'Authorization': f'Bearer {token}'}

        print('[STEP] Bind relay device ...')
        hardware_id = f'STRESS_{uuid.uuid4().hex[:10]}'
        bind_status, bind_data = _api_post_json(
            f'{args.server}/api/deviceRegistry/bindRelay',
            {'HardwareId': hardware_id, 'Name': f'Load-{hardware_id}'},
            headers=auth_headers,
        )
        if bind_status != 200 or not bind_data.get('Success'):
            raise RuntimeError(f'bind relay failed: status={bind_status}, data={bind_data}')
        business_device_id = bind_data['Data']['BusinessDeviceId']

        print('[STEP] Verify membership gate blocks sync before activation ...')
        probe_frame = _build_frame(integer_value=999, decimal_places=2)
        probe_ts = _now_utc()
        probe_sig = _compute_signature(args.secret, probe_ts, probe_frame)
        pre_status, pre_data = _api_post_json(
            f'{args.server}/api/relayIngest/upload',
            {
                'HardwareId': hardware_id,
                'PayloadHex': probe_frame.hex(),
                'Timestamp': probe_ts,
                'Signature': probe_sig,
            },
        )

        print('[STEP] Admin grants membership ...')
        admin_session = requests.Session()
        r_login = admin_session.post(
            f'{args.server}/login',
            data={'login_name': 'admin', 'password': 'admin123'},
            allow_redirects=False,
            timeout=15,
        )
        if r_login.status_code not in (302, 303):
            raise RuntimeError(f'admin login failed: status={r_login.status_code}')

        auth_status, auth_payload = _api_get_json(f'{args.server}/api/auth/authToken', headers=auth_headers)
        if auth_status != 200 or not auth_payload.get('Success'):
            raise RuntimeError(f'auth token inspect failed: status={auth_status}, data={auth_payload}')
        user_id = int(auth_payload['UserId'])

        grant_status, grant_data = _api_post_json(
            f'{args.server}/api/admin/membership/grant',
            {'user_id': user_id, 'duration_days': 30, 'note': 'relay_e2e_stress auto grant'},
            session=admin_session,
        )
        if grant_status != 200 or not grant_data.get('flag'):
            raise RuntimeError(f'grant membership failed: status={grant_status}, data={grant_data}')

        print('[STEP] Run relay_simulator synthetic stress ...')
        sim_cmd = [
            args.python,
            str(relay_simulator),
            '--mode',
            'synthetic',
            '--server',
            args.server,
            '--hardware-id',
            hardware_id,
            '--secret',
            args.secret,
            '--duration-sec',
            str(max(1, int(args.duration_sec))),
            '--interval-ms',
            str(max(0, int(args.interval_ms))),
            '--min-integer',
            '100',
            '--max-integer',
            '9999',
            '--decimal-places',
            '2',
        ]
        sim = subprocess.run(
            sim_cmd,
            cwd=str(relay_simulator.parent),
            capture_output=True,
            text=True,
            timeout=max(30, int(args.duration_sec) + 90),
            check=False,
        )
        if sim.returncode != 0:
            raise RuntimeError(f'simulator failed: rc={sim.returncode}, stderr={sim.stderr.strip()}')

        summary_line = None
        for line in sim.stdout.splitlines()[::-1]:
            if line.startswith('SUMMARY_JSON:'):
                summary_line = line
                break
        if not summary_line:
            raise RuntimeError('simulator summary not found')
        sim_summary = json.loads(summary_line[len('SUMMARY_JSON:'):])

        print('[STEP] Validate server-side counters ...')
        stream_status, stream_data = _api_get_json(
            f'{args.server}/api/measurement/stream/{business_device_id}?limit=2000',
            headers=auth_headers,
        )
        if stream_status != 200 or not stream_data.get('Success'):
            raise RuntimeError(f'measurement stream failed: status={stream_status}, data={stream_data}')

        dev_status, dev_data = _api_get_json(f'{args.server}/api/deviceRegistry/myDevices', headers=auth_headers)
        if dev_status != 200 or not dev_data.get('Success'):
            raise RuntimeError(f'my devices failed: status={dev_status}, data={dev_data}')

        target_dev = None
        for d in dev_data.get('Data', []):
            if d.get('BusinessDeviceId') == business_device_id:
                target_dev = d
                break

        measurement_total = int(stream_data.get('TotalCount', len(stream_data.get('Data', []))))
        device_total_packets = int(target_dev.get('TotalPackets', 0)) if target_dev else 0

        loss_rate = float(sim_summary.get('loss_rate_pct', 100.0))
        pass_flag = (
            pre_status == 403
            and int(sim_summary.get('app_success', 0)) > 0
            and measurement_total > 0
            and device_total_packets > 0
            and loss_rate < 10.0
        )

        report = {
            'run_time_utc': datetime.now(timezone.utc).isoformat(),
            'server': args.server,
            'hardware_id': hardware_id,
            'business_device_id': business_device_id,
            'duration_sec': int(args.duration_sec),
            'interval_ms': int(args.interval_ms),
            'membership_gate_precheck': {
                'status_code': pre_status,
                'success': bool(pre_data.get('Success', False)),
                'message': pre_data.get('Message', ''),
                'code': pre_data.get('Code', ''),
            },
            'simulator': sim_summary,
            'server_validation': {
                'measurement_total_count': measurement_total,
                'device_total_packets': device_total_packets,
                'device_last_data_time': target_dev.get('LastDataTime') if target_dev else None,
            },
            'pass': pass_flag,
            'notes': 'PASS threshold: precheck=403, app_success>0, server_count>0, loss<10%',
        }

        json_path, md_path = _write_report(root_dir, report)

        print('\n=== Relay E2E Stress Completed ===')
        print(f"PASS={report['pass']}")
        print(f"Precheck(status)={pre_status}")
        print(f"Throughput(fps)={sim_summary.get('throughput_fps')}  Loss(%)={sim_summary.get('loss_rate_pct')}")
        print(f"MeasurementTotal={measurement_total}  DeviceTotalPackets={device_total_packets}")
        print(f"Report JSON: {json_path}")
        print(f"Report MD  : {md_path}")

    finally:
        if server_proc is not None and server_proc.poll() is None:
            server_proc.terminate()
            try:
                server_proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                server_proc.kill()


if __name__ == '__main__':
    main()
