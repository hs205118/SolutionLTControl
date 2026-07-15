from __future__ import annotations

import base64
import hashlib
import json
import os
import re
import threading
import time
import uuid
import shutil
from datetime import datetime, timezone
from pathlib import Path

from flask import Blueprint, Response, current_app, g, jsonify, request, stream_with_context

from extensions import db
from models.device import DeviceBinding
from models.measurement import MeasurementReport, MonitorMeasurementSession
from models.user import User
from storage.report_service import seal_session_report, serialize_manifest
from storage.sqlite_session_store import get_session_data_store
from utils import jwt_required


measurement_v2_bp = Blueprint('measurement_v2', __name__)
_range_pattern = re.compile(r'^bytes=(\d*)-(\d*)$')
_download_lock = threading.Lock()
_active_downloads: dict[int, int] = {}


def _canonical_records_checksum(records: list[dict]) -> str:
    """Return a checksum that is independent of JSON object insertion order."""
    # 修改时间：2026-07-15  修改原因：Flask 默认会在 jsonify 时递归排序
    # JSON 对象键，原先却按 Python dict 插入顺序计算校验值。Flutter 根据
    # 收到的已排序 JSON 重算时永远不匹配，导致本地采集数据在远程
    # 采集卡片持续显示“暂无设备数据”。这里递归按键排序，使校验值
    # 只取决于 JSON 内容，不再取决于 Python/Flask/Dart 各自的字段顺序。
    payload = json.dumps(
        records,
        ensure_ascii=False,
        sort_keys=True,
        separators=(',', ':'),
    ).encode('utf-8')
    return hashlib.sha256(payload).hexdigest()


def _current_user():
    return User.query.filter_by(id=g.jwt_user_id, is_deleted=False).first()


def _session_access(session_id: int, *, write: bool = False, download: bool = False):
    session = MonitorMeasurementSession.query.filter_by(id=session_id, is_deleted=False).first()
    user = _current_user()
    if not session or not user:
        return None, None
    if user.is_admin:
        return session, None
    binding = DeviceBinding.query.filter_by(
        user_id=user.id,
        device_id=session.device_id,
        is_deleted=False,
    ).first()
    if not binding:
        return None, None
    if write and not binding.can_measure:
        return None, binding
    if download and not binding.can_download:
        return None, binding
    if not write and not download and not binding.can_view:
        return None, binding
    return session, binding


def _error(message: str, status: int, code: str):
    return jsonify(success=False, Success=False, message=message, Message=message, code=code), status


def _has_sufficient_storage(root_dir: str | os.PathLike) -> bool:
    """Return whether uploads may continue under the configured disk guard."""
    minimum_free_ratio = float(current_app.config.get('MEASUREMENT_MIN_FREE_RATIO', 0.10))
    if minimum_free_ratio <= 0:
        return True
    usage = shutil.disk_usage(root_dir)
    return not usage.total or usage.free / usage.total >= minimum_free_ratio


def _decode_payload(record: dict):
    payload = record.get('payload')
    if record.get('payload_encoding') == 'base64':
        try:
            return base64.b64decode(str(payload), validate=True)
        except Exception as exc:
            raise ValueError('payload is not valid base64') from exc
    return payload


def _session_meta(session: MonitorMeasurementSession) -> dict:
    return {
        'session_id': session.id,
        'test_name': session.report_name or '',
        'start_time_ms': int(session.started_at.replace(tzinfo=timezone.utc).timestamp() * 1000)
        if session.started_at else None,
        'created_at': datetime.now(timezone.utc).isoformat(),
        'server_version': current_app.config.get('APP_VERSION', '1.0.0'),
    }


@measurement_v2_bp.route('/measurement/batches', methods=['POST'])
@jwt_required
def upload_batch():
    if request.content_length and request.content_length > int(
        current_app.config['MEASUREMENT_UPLOAD_MAX_BYTES']
    ):
        return _error('Upload body exceeds configured limit', 413, 'BATCH_BYTES_TOO_LARGE')
    body = request.get_json(silent=True) or {}
    try:
        session_id = int(body.get('session_id'))
    except (TypeError, ValueError):
        return _error('session_id is required', 400, 'INVALID_SESSION_ID')
    session, binding = _session_access(session_id, write=True)
    if not session:
        return _error('Session not found or no write permission', 403, 'SESSION_FORBIDDEN')
    if session.status not in ('running', 'paused') or session.report_status in ('CREATING', 'READY'):
        return _error('Session is not accepting uploads', 409, 'SESSION_NOT_RUNNING')

    producer_device_id = str(body.get('producer_device_id') or '').strip()
    batch_id = str(body.get('batch_id') or '').strip()
    streams = body.get('streams')
    if not producer_device_id or len(producer_device_id) > 128:
        return _error('producer_device_id is required', 400, 'INVALID_PRODUCER')
    if not batch_id or len(batch_id) > 200:
        return _error('batch_id is required', 400, 'INVALID_BATCH_ID')
    if not isinstance(streams, list) or not streams:
        return _error('streams must be a non-empty array', 400, 'INVALID_STREAMS')
    if len(streams) > int(current_app.config['MEASUREMENT_SYNC_MAX_STREAMS']):
        return _error('Too many streams', 413, 'TOO_MANY_STREAMS')

    total_records = 0
    normalized_streams = []
    try:
        for stream in streams:
            stream_id = int(stream.get('stream_id'))
            config_id = int(stream.get('config_id'))
            if stream_id <= 0 or config_id <= 0:
                raise ValueError('stream_id and config_id must be positive integers')
            records = stream.get('records')
            if not isinstance(records, list):
                raise ValueError('records must be an array')
            total_records += len(records)
            normalized_records = []
            for record in records:
                collect_time_ms = int(record.get('collect_time_ms'))
                if collect_time_ms <= 0:
                    raise ValueError('collect_time_ms must be positive')
                normalized_records.append({
                    **record,
                    'payload': _decode_payload(record),
                    'collect_time_ms': collect_time_ms,
                    'source_epoch': int(record.get('source_epoch', body.get('source_epoch', 1)) or 1),
                })
            normalized_streams.append({
                **stream,
                'stream_id': stream_id,
                'config_id': config_id,
                'source_device_id': stream.get('source_device_id') or producer_device_id,
                'records': normalized_records,
            })
    except (TypeError, ValueError) as exc:
        return _error(str(exc), 400, 'INVALID_RECORD')
    if total_records <= 0:
        return _error('batch contains no records', 400, 'EMPTY_BATCH')
    if total_records > 1000:
        return _error('batch exceeds 1000 records', 413, 'BATCH_TOO_LARGE')

    store = get_session_data_store()
    if not _has_sufficient_storage(store.root_dir):
        return _error(
            'Server storage is below the configured safety threshold',
            507,
            'INSUFFICIENT_STORAGE',
        )
    active_path = store.active_path(session.id)
    if active_path.exists() and active_path.stat().st_size >= int(
        current_app.config['MEASUREMENT_FILE_HARD_WARNING_BYTES']
    ):
        current_app.logger.warning(
            'Measurement report file exceeded hard warning session_id=%s size=%s',
            session.id,
            active_path.stat().st_size,
        )

    try:
        result = store.append_batch(
            session.id,
            {
                'batch_id': batch_id,
                'producer_device_id': producer_device_id,
                'source_epoch': int(body.get('source_epoch') or 1),
                'streams': normalized_streams,
            },
            _session_meta(session),
        )
    except Exception:
        current_app.logger.exception('SQLite measurement batch commit failed session_id=%s', session.id)
        return _error('Measurement batch could not be committed', 503, 'SQLITE_COMMIT_FAILED')

    if not result.get('duplicate'):
        accepted = int(result.get('accepted_count') or 0)
        now = datetime.now(timezone.utc).replace(tzinfo=None)
        session.record_count = int(session.record_count or 0) + accepted
        session.last_data_time = now
        session.update_date_time = now
        db.session.commit()
    return jsonify(Success=True, **result)


@measurement_v2_bp.route('/measurement/sync', methods=['POST'])
@jwt_required
def sync_measurements():
    body = request.get_json(silent=True) or {}
    try:
        session_id = int(body.get('session_id'))
    except (TypeError, ValueError):
        return _error('session_id is required', 400, 'INVALID_SESSION_ID')
    session, _binding = _session_access(session_id)
    if not session:
        return _error('Session not found or no view permission', 403, 'SESSION_FORBIDDEN')
    requested = body.get('streams')
    if not isinstance(requested, list) or not requested:
        return _error('streams must be a non-empty array', 400, 'INVALID_STREAMS')
    max_streams = int(current_app.config['MEASUREMENT_SYNC_MAX_STREAMS'])
    if len(requested) > max_streams:
        return _error(f'streams exceeds {max_streams}', 413, 'TOO_MANY_STREAMS')
    max_records = min(
        max(1, int(body.get('max_records') or 5000)),
        int(current_app.config['MEASUREMENT_SYNC_MAX_RECORDS']),
    )
    max_bytes = min(
        max(1024, int(body.get('max_bytes') or 1024 * 1024)),
        int(current_app.config['MEASUREMENT_SYNC_MAX_BYTES']),
    )
    per_stream_bytes = min(
        int(current_app.config['MEASUREMENT_SYNC_STREAM_MAX_BYTES']),
        max(1024, max_bytes // len(requested)),
    )
    per_stream_records = max(1, max_records // len(requested))
    store = get_session_data_store()
    response_streams = []
    total_count = 0
    total_bytes = 0
    has_more = False
    try:
        for requested_stream in requested:
            stream_id = int(requested_stream.get('stream_id'))
            acked_seq = max(0, int(requested_stream.get('acked_seq') or 0))
            allowance_records = min(per_stream_records, max_records - total_count)
            allowance_bytes = min(per_stream_bytes, max_bytes - total_bytes)
            if allowance_records <= 0 or allowance_bytes <= 0:
                has_more = True
                break
            records, source = store.read_after(
                session_id, stream_id, acked_seq, allowance_records, allowance_bytes
            )
            payload_bytes = json.dumps(records, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
            _first, last_available = store.get_stream_range(session_id, stream_id)
            to_seq = int(records[-1]['seq']) if records else acked_seq
            stream_has_more = bool(last_available is not None and to_seq < last_available)
            checksum = _canonical_records_checksum(records)
            response_streams.append({
                'stream_id': stream_id,
                'from_seq': int(records[0]['seq']) if records else None,
                'to_seq': to_seq,
                'record_count': len(records),
                'has_more': stream_has_more,
                'source': source,
                'checksum': checksum,
                'checksum_algorithm': 'sha256-json-c14n-v1',
                'records': records,
            })
            total_count += len(records)
            total_bytes += len(payload_bytes)
            has_more = has_more or stream_has_more
    except (TypeError, ValueError) as exc:
        return _error(str(exc), 400, 'INVALID_CURSOR')
    status = {
        'running': 'RUNNING', 'paused': 'PAUSED', 'ended': 'COMPLETING',
        'saved': 'COMPLETED',
    }.get(session.status, session.status.upper())
    return jsonify(
        Success=True,
        success=True,
        sync_id=f'sync_{uuid.uuid4().hex[:12]}',
        session_status=status,
        has_more=has_more,
        record_count=total_count,
        byte_count=total_bytes,
        streams=response_streams,
    )


@measurement_v2_bp.route('/sessions/<int:session_id>/complete', methods=['POST'])
@jwt_required
def complete_session(session_id):
    session, _binding = _session_access(session_id, write=True)
    if not session:
        return _error('Session not found or no write permission', 403, 'SESSION_FORBIDDEN')
    if session.status == 'saved' and session.report_status == 'READY':
        report = MeasurementReport.query.filter_by(
            session_id=session.id,
            report_version=session.current_report_version,
            status='READY',
            is_deleted=False,
        ).first()
        return jsonify(Success=True, success=True, manifest=serialize_manifest(report))
    if session.status not in ('running', 'paused', 'ended'):
        return _error('Session cannot be completed in its current state', 409, 'INVALID_SESSION_STATUS')
    body = request.get_json(silent=True) or {}
    report_name = str(body.get('report_name') or session.report_name or f'Report {session.id}').strip()
    session.status = 'ended'
    session.report_name = report_name[:120]
    session.ended_at = session.ended_at or datetime.now(timezone.utc).replace(tzinfo=None)
    session.report_status = 'COMPLETING'
    db.session.commit()
    try:
        report = seal_session_report(session)
    except Exception:
        current_app.logger.exception('Report seal failed session_id=%s', session.id)
        return _error('Report seal failed; active data was retained', 503, 'REPORT_SEAL_FAILED')
    return jsonify(Success=True, success=True, manifest=serialize_manifest(report))


@measurement_v2_bp.route('/reports/<int:session_id>/manifest', methods=['GET'])
@jwt_required
def report_manifest(session_id):
    session, _binding = _session_access(session_id, download=True)
    if not session:
        return _error('Report not found or no download permission', 403, 'REPORT_FORBIDDEN')
    report = MeasurementReport.query.filter_by(
        session_id=session.id,
        report_version=session.current_report_version,
        status='READY',
        is_deleted=False,
    ).first()
    if not report:
        return _error('Report is not ready', 409, 'REPORT_NOT_READY')
    return jsonify(Success=True, success=True, **serialize_manifest(report))


def _parse_range(value: str | None, size: int):
    if not value:
        return None
    match = _range_pattern.match(value.strip())
    if not match:
        raise ValueError('invalid Range header')
    start_text, end_text = match.groups()
    if not start_text:
        suffix = int(end_text or 0)
        if suffix <= 0:
            raise ValueError('invalid suffix range')
        start = max(0, size - suffix)
        end = size - 1
    else:
        start = int(start_text)
        end = int(end_text) if end_text else size - 1
    if start >= size or start < 0 or end < start:
        raise ValueError('range not satisfiable')
    return start, min(end, size - 1)


@measurement_v2_bp.route(
    '/reports/<int:session_id>/versions/<int:version>/download',
    methods=['GET', 'HEAD'],
)
@jwt_required
def download_report(session_id, version):
    session, _binding = _session_access(session_id, download=True)
    if not session:
        return _error('Report not found or no download permission', 403, 'REPORT_FORBIDDEN')
    report = MeasurementReport.query.filter_by(
        session_id=session.id,
        report_version=version,
        status='READY',
        is_deleted=False,
    ).first()
    if not report or not report.file_path:
        return _error('Report version is not ready', 404, 'REPORT_NOT_FOUND')
    root = Path(current_app.config['MEASUREMENT_REPORT_DIR']).resolve()
    path = Path(report.file_path).resolve()
    try:
        path.relative_to(root)
    except ValueError:
        current_app.logger.error('Rejected report path outside storage root report_id=%s', report.id)
        return _error('Report file is unavailable', 404, 'REPORT_FILE_INVALID')
    if not path.is_file():
        return _error('Report file is unavailable', 404, 'REPORT_FILE_MISSING')
    size = path.stat().st_size
    if size > int(current_app.config['REPORT_MAX_DOWNLOAD_BYTES']):
        return _error('Report exceeds download size limit', 413, 'REPORT_TOO_LARGE')

    range_header = request.headers.get('Range')
    if range_header and request.headers.get('If-Range') not in (None, report.etag):
        range_header = None
    try:
        selected = _parse_range(range_header, size)
    except ValueError:
        response = Response(status=416)
        response.headers['Content-Range'] = f'bytes */{size}'
        response.headers['Accept-Ranges'] = 'bytes'
        response.headers['ETag'] = report.etag
        return response
    start, end = selected or (0, size - 1)
    content_length = max(0, end - start + 1)

    user_id = int(g.jwt_user_id)
    max_downloads = int(current_app.config['REPORT_MAX_CONCURRENT_DOWNLOADS_PER_USER'])
    with _download_lock:
        current = _active_downloads.get(user_id, 0)
        if current >= max_downloads:
            return _error('Too many concurrent report downloads', 429, 'DOWNLOAD_LIMIT')
        _active_downloads[user_id] = current + 1

    def generate():
        try:
            started_at = time.monotonic()
            sent = 0
            bytes_per_second = max(0, int(current_app.config['REPORT_DOWNLOAD_BYTES_PER_SECOND']))
            with path.open('rb') as report_file:
                report_file.seek(start)
                remaining = content_length
                while remaining > 0:
                    chunk = report_file.read(min(1024 * 1024, remaining))
                    if not chunk:
                        break
                    remaining -= len(chunk)
                    sent += len(chunk)
                    yield chunk
                    if bytes_per_second:
                        expected_elapsed = sent / bytes_per_second
                        delay = expected_elapsed - (time.monotonic() - started_at)
                        if delay > 0:
                            time.sleep(min(delay, 1.0))
        finally:
            with _download_lock:
                left = _active_downloads.get(user_id, 1) - 1
                if left > 0:
                    _active_downloads[user_id] = left
                else:
                    _active_downloads.pop(user_id, None)

    headers = {
        'Content-Type': 'application/vnd.sqlite3',
        'Content-Disposition': f'attachment; filename="session_{session_id}_v{version}.sqlite"',
        'Content-Length': str(content_length),
        'Accept-Ranges': 'bytes',
        'ETag': report.etag,
    }
    status = 206 if selected else 200
    if selected:
        headers['Content-Range'] = f'bytes {start}-{end}/{size}'
    if request.method == 'HEAD':
        with _download_lock:
            left = _active_downloads.get(user_id, 1) - 1
            if left > 0:
                _active_downloads[user_id] = left
            else:
                _active_downloads.pop(user_id, None)
        return Response(status=status, headers=headers)
    return Response(stream_with_context(generate()), status=status, headers=headers)
