from __future__ import annotations

import hashlib
import json
from datetime import datetime, timezone

from .sqlite_session_store import get_session_data_store


def _epoch_ms(value: datetime | None) -> int:
    value = value or datetime.now(timezone.utc)
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return int(value.timestamp() * 1000)


def append_measurement_packets(*, session, device, packets: list[dict], batch_id: str,
                          producer_device_id: str, source_type: str) -> dict:
    """把不同入口的解析结果归一化后写入会话 SQLite。

    修改时间：2026-07-14  修改原因：说明手机/电脑/中转数据在服务端的汇合点。
    packets 可以来自手机/电脑 HTTP 同步、HTTP 中转或 TCP 中转。这里统一字段命名和
    时间格式，以 device.id 作为 stream_id，随后交给 SessionDataStore。此函数不写
    MySQL：调用方必须在 SQLite 成功后再提交会话计数等关系型基础元数据。
    """
    records = []
    for index, packet in enumerate(packets):
        measured_at = packet.get('measured_at')
        payload = {
            'Time': measured_at.strftime('%Y-%m-%d %H:%M:%S') if measured_at else '',
            'TimeIso': measured_at.isoformat() if measured_at else '',
            'Value': packet.get('value'),
            'ShowValue': packet.get('show_value'),
            'DeviceCode': packet.get('device_code'),
            'UnitCode': packet.get('unit_code'),
            'DecimalPlaces': packet.get('decimal_places', 0),
            'PayloadHex': packet.get('payload_hex'),
            'RawPacketHex': packet.get('raw_packet_hex') or packet.get('payload_hex'),
        }
        records.append({
            'producer_seq': packet.get('producer_seq'),
            'source_epoch': int(packet.get('source_epoch') or 1),
            'collect_time_ms': _epoch_ms(measured_at),
            'payload': payload,
        })
    stream_id = int(device.id)
    # batch_id 进入 SQLite 的 upload_batches 表，用于网络重试时识别已提交批次；
    # 真正的测量 payload 进入 measurement_records 表。
    return get_session_data_store().append_batch(
        session.id,
        {
            'batch_id': str(batch_id),
            'producer_device_id': producer_device_id,
            'source_epoch': 1,
            'streams': [{
                'stream_id': stream_id,
                'config_id': int(device.id),
                'source_device_id': producer_device_id,
                'channel_id': 'channel_1',
                'stream_name': device.name,
                'data_type': 'measurement',
                'config_name': device.name,
                'config_snapshot': {
                    'device_id': device.id,
                    'business_device_id': device.business_device_id,
                    'hardware_id': device.hardware_id or '',
                    'source_type': source_type,
                },
                'records': records,
            }],
        },
        {
            'session_id': session.id,
            'test_name': session.report_name or '',
            'start_time_ms': _epoch_ms(session.started_at),
            'created_at': datetime.now(timezone.utc).isoformat(),
            'status': 'RUNNING',
        },
    )


def deterministic_batch_id(prefix: str, packets: list[dict]) -> str:
    canonical = json.dumps(packets, ensure_ascii=False, sort_keys=True, default=str, separators=(',', ':'))
    digest = hashlib.sha256(canonical.encode('utf-8')).hexdigest()[:24]
    return f'{prefix}-{digest}'[:200]


def read_measurement_items(session_id: int, stream_id: int, after_seq: int = 0,
                      limit: int = 5000) -> tuple[list[dict], bool]:
    store = get_session_data_store()
    records, _source = store.read_after(
        session_id,
        stream_id,
        after_seq,
        max(1, limit),
        64 * 1024 * 1024,
        prefer_cache=False,
    )
    items = []
    for record in records:
        payload = record.get('payload_json')
        if not isinstance(payload, dict):
            continue
        items.append({
            'Seq': record['seq'],
            'Time': payload.get('Time') or '',
            'TimeIso': payload.get('TimeIso') or '',
            'Value': payload.get('Value'),
            'ShowValue': payload.get('ShowValue'),
            'DeviceCode': payload.get('DeviceCode'),
            'UnitCode': payload.get('UnitCode'),
            'DecimalPlaces': payload.get('DecimalPlaces') or 0,
            'PayloadHex': payload.get('PayloadHex'),
        })
    _first, last_seq = store.get_stream_range(session_id, stream_id)
    returned_last = int(records[-1]['seq']) if records else after_seq
    return items, bool(last_seq is not None and returned_last < last_seq)


def measurement_stats(session_id: int, stream_id: int) -> dict:
    items, has_more = read_measurement_items(session_id, stream_id, limit=10_000_000)
    values = [float(item['Value']) for item in items if item.get('Value') is not None]
    decimal_places = max([int(item.get('DecimalPlaces') or 0) for item in items] or [0])
    return {
        'count': len(items),
        'min': min(values) if values else None,
        'max': max(values) if values else None,
        'avg': sum(values) / len(values) if values else None,
        'decimal_places': decimal_places,
        'has_more': has_more,
    }
