#!/usr/bin/env python3
"""Closed-loop HTTP load test that writes a reviewable Markdown baseline."""

# 时间：2026-07-16 详细注释：新增无第三方压测框架依赖的闭环并发工具；
# 影响正式环境分级验收流程，自动留存 P50/P95/P99、RPS、429/503、峰值在途请求
# 和 readiness 队列深度；关键原因是让架构大改后的容量判断有可比较、可审计的数据基线。
from __future__ import annotations

import argparse
import json
import math
import os
import threading
import time
import uuid
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


def _render(value, worker_id: int, request_id: int):
    replacements = {
        '{{worker_id}}': worker_id,
        '{{request_id}}': request_id,
        '{{timestamp_ms}}': int(time.time() * 1000),
        '{{uuid}}': uuid.uuid4().hex,
    }
    if isinstance(value, dict):
        return {key: _render(item, worker_id, request_id) for key, item in value.items()}
    if isinstance(value, list):
        return [_render(item, worker_id, request_id) for item in value]
    if isinstance(value, str):
        if value in replacements:
            return replacements[value]
        for marker, replacement in replacements.items():
            value = value.replace(marker, str(replacement))
    return value


def _percentile(values: list[float], percentile: float) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    index = max(0, min(len(ordered) - 1, math.ceil(percentile * len(ordered)) - 1))
    return ordered[index]


def _request(url: str, method: str, headers: dict[str, str], payload=None, timeout=30):
    body = None if payload is None else json.dumps(payload).encode('utf-8')
    request = Request(url, data=body, headers=headers, method=method)
    try:
        with urlopen(request, timeout=timeout) as response:
            return response.status, response.read()
    except HTTPError as exc:
        return exc.code, exc.read()


def _parse_headers(items: list[str]) -> dict[str, str]:
    headers = {'Content-Type': 'application/json; charset=UTF-8'}
    for item in items:
        if ':' not in item:
            raise ValueError(f'invalid --header value: {item!r}')
        name, value = item.split(':', 1)
        headers[name.strip()] = value.strip()
    return headers


def _write_report(path: Path, args, elapsed: float, latencies, statuses, errors,
                  peak_inflight: int, health_samples: list[dict]):
    total = len(latencies)
    success = sum(count for status, count in statuses.items() if 200 <= status < 300)
    queue_totals = [int(row.get('QueueDepthTotal') or 0) for row in health_samples]
    queue_maxes = [int(row.get('QueueDepthMax') or 0) for row in health_samples]
    lines = [
        '# 并发架构压测基线',
        '',
        f'> 生成时间：{datetime.now(timezone.utc).isoformat()}',
        f'> 目标：`{args.url}`',
        '',
        '<!-- 时间：2026-07-16 详细注释：该文档由 concurrency_load_test.py 生成，用于留存每次真实压测参数与结果，便于后续版本做同口径回归比较。 -->',
        '',
        '| 指标 | 结果 |',
        '|---|---:|',
        f'| 配置并发 | {args.concurrency} |',
        f'| 实际时长 | {elapsed:.2f} s |',
        f'| 总请求 | {total} |',
        f'| 成功率 | {(success / total * 100 if total else 0):.2f}% |',
        f'| 实际 RPS | {(total / elapsed if elapsed else 0):.2f} |',
        f'| 峰值在途请求 | {peak_inflight} |',
        f'| P50 | {_percentile(latencies, 0.50):.2f} ms |',
        f'| P95 | {_percentile(latencies, 0.95):.2f} ms |',
        f'| P99 | {_percentile(latencies, 0.99):.2f} ms |',
        f'| HTTP 429 | {statuses.get(429, 0)} |',
        f'| HTTP 503 | {statuses.get(503, 0)} |',
        f'| 队列总深度峰值 | {max(queue_totals or [0])} |',
        f'| 单分区深度峰值 | {max(queue_maxes or [0])} |',
        '',
        '## HTTP 状态码',
        '',
    ]
    lines.extend(f'- `{status}`: {count}' for status, count in sorted(statuses.items()))
    if errors:
        lines.extend(['', '## 客户端错误', ''])
        lines.extend(f'- `{message}`: {count}' for message, count in errors.most_common())
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text('\n'.join(lines) + '\n', encoding='utf-8')


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--url', required=True, help='JSON endpoint under test')
    parser.add_argument('--payload-file', required=True, type=Path)
    parser.add_argument('--header', action='append', default=[], help='Header: value')
    parser.add_argument(
        '--bearer-token-env',
        help='Read the bearer token from this environment variable (keeps it out of argv)',
    )
    parser.add_argument('--health-url', help='GET readiness URL sampled once per second')
    parser.add_argument('--concurrency', type=int, required=True)
    parser.add_argument('--duration', type=float, default=300)
    parser.add_argument('--interval-ms', type=float, default=0)
    parser.add_argument('--timeout', type=float, default=30)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if args.concurrency < 1 or args.duration <= 0 or args.interval_ms < 0:
        parser.error('concurrency/duration must be positive and interval-ms cannot be negative')

    template = json.loads(args.payload_file.read_text(encoding='utf-8'))
    headers = _parse_headers(args.header)
    if args.bearer_token_env:
        token = os.environ.get(args.bearer_token_env, '')
        if not token:
            parser.error(f'environment variable {args.bearer_token_env!r} is empty')
        headers['Authorization'] = f'Bearer {token}'
    lock = threading.Lock()
    latencies: list[float] = []
    statuses: Counter[int] = Counter()
    errors: Counter[str] = Counter()
    health_samples: list[dict] = []
    inflight = peak_inflight = request_sequence = 0
    stop_at = time.monotonic() + args.duration
    started = time.monotonic()

    def worker(worker_id: int):
        nonlocal inflight, peak_inflight, request_sequence
        while time.monotonic() < stop_at:
            with lock:
                request_sequence += 1
                current_request = request_sequence
                inflight += 1
                peak_inflight = max(peak_inflight, inflight)
            request_started = time.monotonic()
            try:
                payload = _render(template, worker_id, current_request)
                status, _ = _request(args.url, 'POST', headers, payload, args.timeout)
                with lock:
                    statuses[status] += 1
            except (URLError, TimeoutError, OSError, ValueError) as exc:
                with lock:
                    errors[type(exc).__name__] += 1
            finally:
                latency = (time.monotonic() - request_started) * 1000
                with lock:
                    latencies.append(latency)
                    inflight -= 1
            if args.interval_ms:
                time.sleep(args.interval_ms / 1000)

    def sample_health():
        while time.monotonic() < stop_at:
            try:
                status, body = _request(args.health_url, 'GET', {}, timeout=args.timeout)
                if status in (200, 503):
                    health_samples.append(json.loads(body))
            except (URLError, TimeoutError, OSError, ValueError, json.JSONDecodeError):
                pass
            time.sleep(1)

    health_thread = None
    if args.health_url:
        health_thread = threading.Thread(target=sample_health, daemon=True)
        health_thread.start()
    workers = [threading.Thread(target=worker, args=(index,), daemon=True)
               for index in range(args.concurrency)]
    for thread in workers:
        thread.start()
    for thread in workers:
        thread.join()
    if health_thread:
        health_thread.join(timeout=2)

    elapsed = time.monotonic() - started
    _write_report(args.output, args, elapsed, latencies, statuses, errors,
                  peak_inflight, health_samples)
    print(f'wrote {args.output} ({len(latencies)} requests)')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
