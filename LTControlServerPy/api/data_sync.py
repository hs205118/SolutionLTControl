import time
import json
import logging
import binascii
from datetime import datetime, timezone
from flask import Blueprint, request, jsonify, g
from sqlalchemy import and_, or_
from extensions import db
from models.data import (
    DataCollectionRecord, DataCollectionPacket,
    RawDataCollectionRecord, RawDataCollectionPacket,
    DataInspectionRecord, DataInspectionPoint, DataInspectionPacket,
)
from models.log import SyncLog
from utils import jwt_required, get_monotonic_timestamp
from data_quota import (
    SCOPE_INSPECTION,
    SCOPE_LOCAL_COLLECTION,
    get_quota_decision,
)
from dashboard.live_cache import cache_draft_record, clear_draft_record

data_sync_bp = Blueprint('data_sync', __name__)
logger = logging.getLogger(__name__)
MAX_SYNC_UPLOAD_RECORDS = 500
MAX_SYNC_DOWNLOAD_PAGE_SIZE = 500
MAX_INSPECTION_PHOTO_BYTES = 16 * 1024 * 1024

FIELD_MAP = {
    'UId': 'uid', 'CreateDateTime': 'create_date_time', 'UpdateDateTime': 'update_date_time',
    'IsDeleted': 'is_deleted', 'ServerUpdateTime': 'server_update_time',
    'UserCode': 'user_code', 'Version': 'version', 'DataStatus': 'data_status',
    'SyncStatus': 'sync_status', 'DecimalPlaces': 'decimal_places', 'Value': 'value',
    'MtCode': 'mt_code', 'MtName': 'mt_name', 'ShowName': 'show_name',
    'DataCollectionRecordUId': 'data_collection_record_uid',
    'UniteCode': 'unite_code', 'UniteName': 'unite_name',
    'RawData': 'raw_data', 'RawDataCollectionRecordUId': 'raw_data_collection_record_uid',
    'Photo': 'photo', 'InspectionTime': 'inspection_time', 'Location': 'location',
    'InspectionPerson': 'inspection_person', 'InspectionName': 'inspection_name',
    'InspectionMark': 'inspection_mark',
    'DataInspectionRecordUId': 'data_inspection_record_uid',
    'PointName': 'point_name', 'PointMark': 'point_mark',
    'PointOrder': 'point_order', 'DataInspectionPointUId': 'data_inspection_point_uid',
}

REVERSE_MAP = {v: k for k, v in FIELD_MAP.items()}

TABLE_MODEL_MAP = {
    'DataCollectionRecord': DataCollectionRecord,
    'DataCollectionPacket': DataCollectionPacket,
    'RawDataCollectionRecord': RawDataCollectionRecord,
    'RawDataCollectionPacket': RawDataCollectionPacket,
    'DataInspectionRecord': DataInspectionRecord,
    'DataInspectionPoint': DataInspectionPoint,
    'DataInspectionPacket': DataInspectionPacket,
}


def _read_records_payload():
    data = request.get_json(silent=True) or {}
    records = data.get('Records', [])
    if not isinstance(records, list):
        return data, None, (jsonify(Success=False, Message='Records must be an array'), 400)
    if len(records) > MAX_SYNC_UPLOAD_RECORDS:
        return data, None, (
            jsonify(
                Success=False,
                Message=f'Records exceeds maximum batch size {MAX_SYNC_UPLOAD_RECORDS}',
                Code='BATCH_TOO_LARGE',
            ),
            413,
        )
    return data, records, None


def _base64_decoded_size(value):
    if not value or not isinstance(value, str):
        return 0
    stripped = value.split(',', 1)[-1].strip()
    padding = stripped.count('=')
    return max(0, (len(stripped) * 3 // 4) - padding)


def _validate_inspection_photo_size(record):
    photo = record.get('Photo') or record.get('photo')
    if _base64_decoded_size(photo) > MAX_INSPECTION_PHOTO_BYTES:
        return (
            jsonify(
                Success=False,
                Message=f'Photo exceeds maximum size {MAX_INSPECTION_PHOTO_BYTES} bytes',
                Code='PHOTO_TOO_LARGE',
            ),
            413,
        )
    return None


def _normalize_key(d):
    """Normalize incoming record dict: map both 'Uid' and 'UId' variants to the canonical FIELD_MAP keys."""
    result = {}
    for k, v in d.items():
        if k in FIELD_MAP:
            result[k] = v
        elif k == 'Uid':
            result['UId'] = v
        elif k.endswith('Uid') and k[:-3] + 'UId' in FIELD_MAP:
            result[k[:-3] + 'UId'] = v
        else:
            result[k] = v
    return result


def _pascal_to_snake(d):
    d = _normalize_key(d)
    result = {}
    for k, v in d.items():
        snake = FIELD_MAP.get(k, k)
        result[snake] = v
    return result


def _snake_to_pascal(d):
    result = {}
    for k, v in d.items():
        pascal = REVERSE_MAP.get(k, k)
        if isinstance(v, datetime):
            v = v.isoformat()
        result[pascal] = v
    return result


def _model_to_dict(obj, model_cls):
    d = {}
    for col in model_cls.__table__.columns:
        val = getattr(obj, col.name)
        if isinstance(val, datetime):
            val = val.isoformat()
        elif isinstance(val, bytes):
            import base64
            val = base64.b64encode(val).decode('ascii')
        pascal_key = REVERSE_MAP.get(col.name, col.name)
        d[pascal_key] = val
    return d


def _parse_datetime(val):
    if val is None:
        return None
    if isinstance(val, datetime):
        return val
    if isinstance(val, str):
        try:
            dt = datetime.fromisoformat(val.replace('Z', '+00:00'))
            if dt.tzinfo is not None:
                return dt.astimezone(timezone.utc).replace(tzinfo=None)
            return dt
        except ValueError:
            pass
    try:
        for fmt in ('%Y-%m-%dT%H:%M:%S.%fZ', '%Y-%m-%dT%H:%M:%S.%f', '%Y-%m-%dT%H:%M:%SZ', '%Y-%m-%dT%H:%M:%S', '%Y-%m-%d %H:%M:%S'):
            try:
                return datetime.strptime(val, fmt)
            except ValueError:
                continue
    except TypeError:
        # 时间：2026-07-16 详细注释：收窄日期解析的裸异常捕获；影响同步游标
        # 容错，只忽略明确的非字符串输入，避免程序缺陷也被当成普通格式错误吞掉。
        return None
    return None


def _set_model_fields(obj, data, model_cls, exclude=None):
    exclude = exclude or {'id'}
    data = _normalize_key(data)
    import base64
    for col in model_cls.__table__.columns:
        if col.name in exclude:
            continue
        pascal_key = REVERSE_MAP.get(col.name, col.name)
        if pascal_key in data:
            val = data[pascal_key]
            if isinstance(col.type, (db.DateTime,)):
                val = _parse_datetime(val)
            elif isinstance(col.type, (db.LargeBinary,)):
                if val and isinstance(val, str):
                    try:
                        val = base64.b64decode(val)
                    except (binascii.Error, ValueError):
                        val = val.encode('utf-8')
            elif isinstance(col.type, (db.Boolean,)):
                val = bool(val)
            elif isinstance(col.type, (db.Integer, db.SmallInteger, db.BigInteger)):
                if val is not None:
                    try:
                        val = int(val)
                    except (ValueError, TypeError):
                        val = 0
            elif isinstance(col.type, (db.Float,)):
                if val is not None:
                    try:
                        val = float(val)
                    except (ValueError, TypeError):
                        val = 0.0
            setattr(obj, col.name, val)


def _upsert_record(model_cls, record_data, user_code):
    record_data = _normalize_key(record_data)
    uid = record_data.get('UId')
    if not uid:
        return None, 'Missing UId'

    existing = model_cls.query.filter_by(uid=uid).first()
    client_version = record_data.get('Version', 0)
    if client_version is None:
        client_version = 0

    ts = get_monotonic_timestamp()

    if existing is None:
        obj = model_cls()
        _set_model_fields(obj, record_data, model_cls, exclude={'id'})
        obj.server_update_time = ts
        obj.user_code = user_code
        db.session.add(obj)
        return obj, 'new'
    else:
        if client_version > existing.version:
            _set_model_fields(obj=existing, data=record_data, model_cls=model_cls, exclude={'id', 'uid'})
            existing.server_update_time = ts
            existing.user_code = user_code
            return existing, 'updated'
        else:
            return existing, 'skipped'


# ─── Upload Endpoints ──────────────────────────────────────────

@data_sync_bp.route('/collection/upload', methods=['POST'])
@jwt_required
def upload_collection():
    return _handle_upload(
        DataCollectionRecord, DataCollectionPacket,
        child_key='Packets', child_fk_field='data_collection_record_uid',
        table_name='DataCollectionRecord',
        quota_scope=SCOPE_LOCAL_COLLECTION,
        quota_key_func=lambda rec: rec.get('MtCode') or rec.get('ShowName') or rec.get('UId'),
    )


@data_sync_bp.route('/rawCollection/upload', methods=['POST'])
@jwt_required
def upload_raw_collection():
    return _handle_upload(
        RawDataCollectionRecord, RawDataCollectionPacket,
        child_key='Packets', child_fk_field='raw_data_collection_record_uid',
        table_name='RawDataCollectionRecord',
        quota_scope=SCOPE_LOCAL_COLLECTION,
        quota_key_func=lambda rec: rec.get('ShowName') or rec.get('UId'),
    )


@data_sync_bp.route('/inspection/upload', methods=['POST'])
@jwt_required
def upload_inspection():
    """2026-04-16: Added detailed logging for inspection sync debugging"""
    data, records, error_response = _read_records_payload()
    if error_response:
        return error_response
    for rec in records:
        if isinstance(rec, dict):
            photo_error = _validate_inspection_photo_size(rec)
            if photo_error:
                return photo_error
    device_id = data.get('DeviceId', '')
    user_code = g.jwt_user_code

    logger.info(f'Upload DataInspectionRecord: user=[{user_code}] device=[{device_id}] records={len(records)}')

    start = time.time()
    success_uids = []
    failed_uids = []
    new_count = updated_count = skipped_count = error_count = 0
    cached_count = 0
    total_points = 0
    total_packets = 0

    for i, rec in enumerate(records):
        try:
            rec = _normalize_key(rec)
            rec_uid = rec.get('UId', '')
            logger.debug(f'  Record [{i}] uid={rec_uid} version={rec.get("Version")} keys={list(rec.keys())}')
            raw_status = rec.get('DataStatus', rec.get('dataStatus', rec.get('data_status', 1)))
            try:
                data_status = int(raw_status)
            except (TypeError, ValueError):
                data_status = 1
            if data_status != 1:
                cache_draft_record(
                    'inspection',
                    getattr(g, 'jwt_user_id', 0) or 0,
                    rec_uid or f'inspection-{i}',
                    rec,
                )
                cached_count += 1
                skipped_count += 1
                success_uids.append({
                    'UId': rec_uid,
                    'Version': rec.get('Version', 0),
                    'Message': '巡检未保存，已暂存到 Redis，未写入数据库',
                    'CachedOnly': True,
                })
                continue
            if rec_uid:
                clear_draft_record('inspection', getattr(g, 'jwt_user_id', 0) or 0, rec_uid)

            # 修改时间：2026-07-06  修改原因：巡检采集按点位配置限制 packet 数据量；超额配置不再写入新记录，避免单配置无限增长。
            blocked_decision = None
            for pt in rec.get('Points', []) or []:
                if not isinstance(pt, dict):
                    continue
                pt = _normalize_key(pt)
                quota_key = pt.get('MtCode') or pt.get('ShowName') or pt.get('UId')
                decision = get_quota_decision(
                    SCOPE_INSPECTION,
                    user_code,
                    getattr(g, 'jwt_user_id', None),
                    quota_key,
                    pt.get('MtName') or pt.get('ShowName') or '',
                )
                if not decision.allowed:
                    blocked_decision = decision
                    break
            if blocked_decision:
                error_count += 1
                failed_uids.append({
                    'UId': rec_uid,
                    'Version': rec.get('Version', 0),
                    'Message': '当前巡检配置数据记录数已达到上限，请导出历史记录并删除历史报告后再继续采集。',
                    'Code': 'DATA_QUOTA_EXCEEDED',
                    'CurrentCount': blocked_decision.count,
                    'LimitCount': blocked_decision.limit,
                })
                continue

            # 2026-04-16: Use no_autoflush to prevent premature flush when inserting record
            # then querying for points/packets. Fixes "Data too long" autoflush crash.
            with db.session.no_autoflush:
                obj, status = _upsert_record(DataInspectionRecord, rec, user_code)
                if status == 'new':
                    new_count += 1
                elif status == 'updated':
                    updated_count += 1
                else:
                    skipped_count += 1
                logger.debug(f'  Record [{i}] uid={rec_uid} -> {status}')

                # Points
                points = rec.get('Points', [])
                logger.debug(f'  Record [{i}] has {len(points)} points')
                for j, pt_data in enumerate(points):
                    pt_data = _normalize_key(pt_data)
                    pt_data['DataInspectionRecordUId'] = rec.get('UId')
                    pt_uid = pt_data.get('UId', '')
                    pt_obj, pt_status = _upsert_record(DataInspectionPoint, pt_data, user_code)
                    total_points += 1
                    logger.debug(f'    Point [{j}] uid={pt_uid} -> {pt_status}')

                    # Packets under points
                    packets = pt_data.get('Packets', [])
                    for k, pkt_data in enumerate(packets):
                        pkt_data = _normalize_key(pkt_data)
                        pkt_data['DataInspectionPointUId'] = pt_data.get('UId')
                        _upsert_record(DataInspectionPacket, pkt_data, user_code)
                        total_packets += 1

            db.session.commit()
            success_uids.append({'UId': rec.get('UId'), 'Version': rec.get('Version', 0), 'Message': ''})
        except Exception as e:
            db.session.rollback()
            error_count += 1
            logger.error(f'Upload DataInspectionRecord error: uid={rec.get("UId", "")} err={e}', exc_info=True)
            failed_uids.append({'UId': rec.get('UId', ''), 'Version': rec.get('Version', 0), 'Message': str(e)})

    duration = int((time.time() - start) * 1000)
    logger.info(f'Upload DataInspectionRecord done: new={new_count} updated={updated_count} skipped={skipped_count} cached={cached_count} errors={error_count} points={total_points} packets={total_packets} duration={duration}ms')
    _log_sync('Upload', 'DataInspectionRecord', user_code, device_id, len(records),
              'Success' if error_count == 0 else 'Partial', duration)

    return jsonify(
        Success=True,
        NewCount=new_count, UpdatedCount=updated_count,
        SkippedCount=skipped_count, ErrorCount=error_count,
        CachedCount=cached_count,
        TotalCount=len(records),
        ServerTime=datetime.now(timezone.utc).isoformat(),
        Message='OK',
        SuccessRecordUIds=success_uids,
        FailedRecordUIds=failed_uids,
    )


@data_sync_bp.route('/deletedRecords/upload', methods=['POST'])
@jwt_required
def upload_deleted_records():
    data, records, error_response = _read_records_payload()
    if error_response:
        return error_response
    device_id = data.get('DeviceId', '')
    user_code = g.jwt_user_code

    success_uids = []
    failed_uids = []

    try:
        # 修改时间：2026-07-08  修改原因：删除同步上传一次可能涉及多张业务表，统一放在一个事务中提交；任一数据库异常都回滚，避免客户端看到成功但服务端只删除了一部分。
        for rec in records:
            table_name = rec.get('TableName', '')
            record_uid = rec.get('RecordUid') or rec.get('UId', '')
            model = TABLE_MODEL_MAP.get(table_name)
            if not model:
                # Try all tables
                deleted = False
                for m in TABLE_MODEL_MAP.values():
                    obj = m.query.filter_by(uid=record_uid).first()
                    if obj:
                        obj.is_deleted = True
                        deleted = True
                if deleted:
                    success_uids.append({'UId': record_uid, 'TableName': table_name, 'Version': 0, 'Message': ''})
                else:
                    failed_uids.append({'UId': record_uid, 'TableName': table_name, 'Version': 0, 'Message': 'Record not found'})
                continue

            obj = model.query.filter_by(uid=record_uid).first()
            if obj:
                obj.is_deleted = True
                success_uids.append({'UId': record_uid, 'TableName': table_name, 'Version': 0, 'Message': ''})
            else:
                success_uids.append({'UId': record_uid, 'TableName': table_name, 'Version': 0, 'Message': 'Not found, treated as deleted'})
        db.session.commit()
    except Exception as e:
        db.session.rollback()
        logger.error(f'upload_deleted_records transaction failed: user=[{user_code}] device=[{device_id}] err={e}', exc_info=True)
        return jsonify(Success=False, Message=str(e)), 500

    return jsonify(
        Success=True, TotalCount=len(records),
        SuccessRecordUIds=success_uids, FailedRecordUIds=failed_uids,
        ServerTime=datetime.now(timezone.utc).isoformat(), Message='OK',
        NewCount=0, UpdatedCount=0, SkippedCount=0, ErrorCount=len(failed_uids),
    )


# ─── Download Endpoints ────────────────────────────────────────


def _server_report_cache_manifest_item(category, row, title, report_time):
    return {
        'Category': category,
        'ServerId': row.uid,
        'Version': str(row.version or 0),
        'UpdatedAt': (
            row.server_update_time.isoformat()
            if row.server_update_time else (
                row.update_date_time.isoformat() if row.update_date_time else None
            )
        ),
        'Title': title or '',
        'ReportTime': report_time.isoformat() if report_time else None,
    }


@data_sync_bp.route('/reportCache/manifest', methods=['POST'])
@jwt_required
def server_report_cache_manifest():
    """Return complete lightweight inventories for lite and inspection reports."""
    user_code = g.jwt_user_code
    raw_rows = RawDataCollectionRecord.query.filter_by(
        user_code=user_code, is_deleted=False, data_status=1,
    ).all()
    inspection_rows = DataInspectionRecord.query.filter_by(
        user_code=user_code, is_deleted=False, data_status=1,
    ).all()
    data = [
        _server_report_cache_manifest_item(
            'liteCollection', row, row.show_name, row.create_date_time,
        )
        for row in raw_rows
    ] + [
        _server_report_cache_manifest_item(
            'inspection', row, row.inspection_name,
            row.inspection_time or row.create_date_time,
        )
        for row in inspection_rows
    ]
    return jsonify(Success=True, Data=data, TotalCount=len(data), Message='OK')


@data_sync_bp.route('/reportCache/download', methods=['POST'])
@jwt_required
def server_report_cache_download():
    """Download selected server reports with their complete child records."""
    body = request.get_json(silent=True) or {}
    items = body.get('Items', [])
    if not isinstance(items, list):
        return jsonify(Success=False, Message='Items must be an array'), 400
    if len(items) > 50:
        return jsonify(Success=False, Message='At most 50 reports per request'), 400

    user_code = g.jwt_user_code
    result = []
    for requested in items:
        if not isinstance(requested, dict):
            continue
        category = requested.get('Category')
        server_id = str(requested.get('ServerId') or '').strip()
        if not server_id:
            continue
        if category == 'liteCollection':
            record = RawDataCollectionRecord.query.filter_by(
                uid=server_id, user_code=user_code,
                is_deleted=False, data_status=1,
            ).first()
            if not record:
                continue
            detail = _model_to_dict(record, RawDataCollectionRecord)
            packets = RawDataCollectionPacket.query.filter_by(
                raw_data_collection_record_uid=record.uid,
                is_deleted=False,
            ).order_by(RawDataCollectionPacket.create_date_time.asc()).all()
            detail['Packets'] = [
                _model_to_dict(packet, RawDataCollectionPacket)
                for packet in packets
            ]
            summary = _server_report_cache_manifest_item(
                category, record, record.show_name, record.create_date_time,
            )
        elif category == 'inspection':
            record = DataInspectionRecord.query.filter_by(
                uid=server_id, user_code=user_code,
                is_deleted=False, data_status=1,
            ).first()
            if not record:
                continue
            detail = _model_to_dict(record, DataInspectionRecord)
            point_rows = DataInspectionPoint.query.filter_by(
                data_inspection_record_uid=record.uid,
                is_deleted=False,
            ).order_by(DataInspectionPoint.point_order.asc()).all()
            points = []
            for point in point_rows:
                point_data = _model_to_dict(point, DataInspectionPoint)
                packets = DataInspectionPacket.query.filter_by(
                    data_inspection_point_uid=point.uid,
                    is_deleted=False,
                ).order_by(DataInspectionPacket.create_date_time.asc()).all()
                point_data['Packets'] = [
                    _model_to_dict(packet, DataInspectionPacket)
                    for packet in packets
                ]
                points.append(point_data)
            detail['Points'] = points
            summary = _server_report_cache_manifest_item(
                category, record, record.inspection_name,
                record.inspection_time or record.create_date_time,
            )
        else:
            continue
        result.append({'Summary': summary, 'Detail': detail})

    return jsonify(Success=True, Data=result, TotalCount=len(result), Message='OK')


@data_sync_bp.route('/reportCache/delete', methods=['POST'])
@jwt_required
def server_report_cache_delete():
    """Delete complete lite/inspection reports owned by the current user."""
    body = request.get_json(silent=True) or {}
    items = body.get('Items', [])
    if not isinstance(items, list):
        return jsonify(Success=False, Message='Items must be an array'), 400
    if len(items) > 50:
        return jsonify(Success=False, Message='At most 50 reports per request'), 400

    user_code = g.jwt_user_code
    deleted = []
    try:
        for requested in items:
            if not isinstance(requested, dict):
                continue
            category = requested.get('Category')
            server_id = str(requested.get('ServerId') or '').strip()
            if not server_id:
                continue
            now = datetime.now(timezone.utc)
            if category == 'liteCollection':
                record = RawDataCollectionRecord.query.filter_by(
                    uid=server_id, user_code=user_code, is_deleted=False,
                ).first()
                if not record:
                    continue
                record.is_deleted = True
                record.update_date_time = now
                RawDataCollectionPacket.query.filter_by(
                    raw_data_collection_record_uid=server_id,
                    is_deleted=False,
                ).update(
                    {'is_deleted': True, 'update_date_time': now},
                    synchronize_session=False,
                )
            elif category == 'inspection':
                record = DataInspectionRecord.query.filter_by(
                    uid=server_id, user_code=user_code, is_deleted=False,
                ).first()
                if not record:
                    continue
                record.is_deleted = True
                record.update_date_time = now
                point_ids = [row[0] for row in DataInspectionPoint.query.with_entities(
                    DataInspectionPoint.uid,
                ).filter_by(
                    data_inspection_record_uid=server_id, is_deleted=False,
                ).all()]
                if point_ids:
                    DataInspectionPacket.query.filter(
                        DataInspectionPacket.data_inspection_point_uid.in_(point_ids),
                        DataInspectionPacket.is_deleted.is_(False),
                    ).update(
                        {'is_deleted': True, 'update_date_time': now},
                        synchronize_session=False,
                    )
                    DataInspectionPoint.query.filter(
                        DataInspectionPoint.uid.in_(point_ids),
                    ).update(
                        {'is_deleted': True, 'update_date_time': now},
                        synchronize_session=False,
                    )
            else:
                continue
            deleted.append({'Category': category, 'ServerId': server_id})
        db.session.commit()
    except Exception as error:
        db.session.rollback()
        logger.error('Delete cached server reports failed: %s', error, exc_info=True)
        return jsonify(Success=False, Message=str(error)), 500

    return jsonify(Success=True, Data=deleted, TotalCount=len(deleted), Message='OK')

@data_sync_bp.route('/collectionRecords/download', methods=['POST'])
@jwt_required
def download_collection_records():
    return _handle_download(DataCollectionRecord, 'DataCollectionRecord')


@data_sync_bp.route('/collectionPackets/download', methods=['POST'])
@jwt_required
def download_collection_packets():
    return _handle_download(DataCollectionPacket, 'DataCollectionPacket')


@data_sync_bp.route('/rawCollectionRecords/download', methods=['POST'])
@jwt_required
def download_raw_collection_records():
    return _handle_download(RawDataCollectionRecord, 'RawDataCollectionRecord')


@data_sync_bp.route('/rawCollectionPackets/download', methods=['POST'])
@jwt_required
def download_raw_collection_packets():
    return _handle_download(RawDataCollectionPacket, 'RawDataCollectionPacket')


@data_sync_bp.route('/inspectionRecords/download', methods=['POST'])
@jwt_required
def download_inspection_records():
    return _handle_download(DataInspectionRecord, 'DataInspectionRecord')


@data_sync_bp.route('/inspectionPoints/download', methods=['POST'])
@jwt_required
def download_inspection_points():
    return _handle_download(DataInspectionPoint, 'DataInspectionPoint')


@data_sync_bp.route('/inspectionPackets/download', methods=['POST'])
@jwt_required
def download_inspection_packets():
    return _handle_download(DataInspectionPacket, 'DataInspectionPacket')


@data_sync_bp.route('/deletedRecords/download', methods=['POST'])
@jwt_required
def download_deleted_records():
    return jsonify(
        Success=True, TotalCount=0, Data=[],
        ServerTime=datetime.now(timezone.utc).isoformat(),
        LastRecordTime=None, HasMore=False, Message='OK',
    )


@data_sync_bp.route('/getDeletedIds', methods=['POST'])
@jwt_required
def get_deleted_ids():
    data = request.get_json(silent=True) or {}
    user_code = g.jwt_user_code
    try:
        page = max(0, int(data.get('Page', 0)))
    except (TypeError, ValueError):
        return jsonify(Success=False, Message='Invalid Page'), 400
    try:
        page_size = min(
            max(1, int(data.get('PageSize', 100))),
            MAX_SYNC_DOWNLOAD_PAGE_SIZE,
        )
    except (TypeError, ValueError):
        return jsonify(Success=False, Message='Invalid PageSize'), 400

    all_uids = []
    for model in TABLE_MODEL_MAP.values():
        rows = model.query.filter_by(user_code=user_code, is_deleted=True).with_entities(model.uid).all()
        all_uids.extend([r[0] for r in rows])

    total = len(all_uids)
    start = page * page_size
    paged = all_uids[start:start + page_size]
    has_more = (start + page_size) < total

    return jsonify(
        success=True, message='OK',
        data={
            'uids': paged,
            'totalCount': total,
            'page': page,
            'pageSize': page_size,
            'hasMore': has_more,
        }
    )


@data_sync_bp.route('/notifyDeletions', methods=['POST'])
@jwt_required
def notify_deletions():
    data = request.get_json(silent=True) or {}
    uids = data.get('Uids', [])
    user_code = g.jwt_user_code

    try:
        for uid in uids:
            for model in TABLE_MODEL_MAP.values():
                obj = model.query.filter_by(uid=uid).first()
                if obj:
                    obj.is_deleted = True
        db.session.commit()
        logger.info(f'notifyDeletions: user=[{user_code}] deleted {len(uids)} uids')
    except Exception as e:
        db.session.rollback()
        logger.error(f'notifyDeletions error: {e}')
        return jsonify(Success=False, Message=str(e)), 500

    return jsonify(Success=True, Message='OK')


# ─── Helpers ───────────────────────────────────────────────────

def _handle_upload(record_model, packet_model, child_key, child_fk_field, table_name,
                   quota_scope=None, quota_key_func=None):
    data, records, error_response = _read_records_payload()
    if error_response:
        return error_response
    device_id = data.get('DeviceId', '')
    user_code = g.jwt_user_code

    logger.info(f'Upload {table_name}: user=[{user_code}] device=[{device_id}] records={len(records)}')
    start = time.time()
    success_uids = []
    failed_uids = []
    new_count = updated_count = skipped_count = error_count = 0

    for rec in records:
        try:
            rec = _normalize_key(rec)
            # 修改时间：2026-07-06  修改原因：普通/原始采集按配置统计数据记录上限，上传前只查缓存或小时级统计结果，不对每条 packet 实时 COUNT。
            if quota_scope and quota_key_func:
                quota_key = quota_key_func(rec)
                decision = get_quota_decision(
                    quota_scope,
                    user_code,
                    getattr(g, 'jwt_user_id', None),
                    quota_key,
                    rec.get('MtName') or rec.get('ShowName') or '',
                )
                if not decision.allowed:
                    error_count += 1
                    failed_uids.append({
                        'UId': rec.get('UId', ''),
                        'Version': rec.get('Version', 0),
                        'Message': '当前采集配置数据记录数已达到上限，请导出历史记录并删除历史报告后再继续采集。',
                        'Code': 'DATA_QUOTA_EXCEEDED',
                        'CurrentCount': decision.count,
                        'LimitCount': decision.limit,
                    })
                    continue
            # 2026-04-16: Use no_autoflush to prevent premature flush with LargeBinary fields
            with db.session.no_autoflush:
                obj, status = _upsert_record(record_model, rec, user_code)
                if status == 'new':
                    new_count += 1
                elif status == 'updated':
                    updated_count += 1
                else:
                    skipped_count += 1

                for pkt in rec.get(child_key, []):
                    pkt = _normalize_key(pkt)
                    pkt[REVERSE_MAP.get(child_fk_field, child_fk_field)] = rec.get('UId')
                    _upsert_record(packet_model, pkt, user_code)

            db.session.commit()
            success_uids.append({'UId': rec.get('UId'), 'Version': rec.get('Version', 0), 'Message': ''})
        except Exception as e:
            db.session.rollback()
            error_count += 1
            # 时间：2026-07-16 详细注释：上传单条失败保留原有局部回滚与部分成功语义，
            # 同时记录完整堆栈；影响 Record/Packet 入库排障，避免只有 err 文本而无出错位置。
            logger.exception(
                'Upload %s record error: uid=%s err=%s',
                table_name,
                rec.get('UId', ''),
                e,
            )
            failed_uids.append({'UId': rec.get('UId', ''), 'Version': rec.get('Version', 0), 'Message': str(e)})

    duration = int((time.time() - start) * 1000)
    logger.info(f'Upload {table_name} done: new={new_count} updated={updated_count} skipped={skipped_count} errors={error_count} duration={duration}ms')
    _log_sync('Upload', table_name, user_code, device_id, len(records),
              'Success' if error_count == 0 else 'Partial', duration)

    return jsonify(
        Success=True,
        NewCount=new_count, UpdatedCount=updated_count,
        SkippedCount=skipped_count, ErrorCount=error_count,
        TotalCount=len(records),
        ServerTime=datetime.now(timezone.utc).isoformat(),
        Message='OK',
        SuccessRecordUIds=success_uids,
        FailedRecordUIds=failed_uids,
    )


def _handle_download(model_cls, table_name):
    data = request.get_json(silent=True) or {}
    last_sync_time = _parse_datetime(data.get('LastSyncTime'))
    last_record_uid = data.get('LastRecordUId') or data.get('LastSyncUId') or data.get('CursorUId')
    user_code = g.jwt_user_code
    try:
        page_size = min(
            max(1, int(data.get('PageSize', 100))),
            MAX_SYNC_DOWNLOAD_PAGE_SIZE,
        )
    except (TypeError, ValueError):
        return jsonify(Success=False, Message='Invalid PageSize'), 400

    query = model_cls.query.filter_by(is_deleted=False, user_code=user_code)
    if last_sync_time:
        if last_record_uid:
            query = query.filter(or_(
                model_cls.server_update_time > last_sync_time,
                and_(
                    model_cls.server_update_time == last_sync_time,
                    model_cls.uid > last_record_uid,
                ),
            ))
        else:
            query = query.filter(model_cls.server_update_time > last_sync_time)
    total = query.count()
    page_query = query.order_by(model_cls.server_update_time.asc(), model_cls.uid.asc()).limit(page_size)

    rows = page_query.all()
    result = [_model_to_dict(r, model_cls) for r in rows]

    last_record_time = None
    last_record_uid = None
    if rows:
        last_record_time = rows[-1].server_update_time
        last_record_uid = rows[-1].uid
        if last_record_time:
            last_record_time = last_record_time.isoformat()

    has_more = len(rows) < total

    logger.info(f'Download {table_name}: user=[{user_code}] returned={len(rows)} total={total} has_more={has_more}')
    return jsonify(
        Success=True, TotalCount=total, Data=result,
        ServerTime=datetime.now(timezone.utc).isoformat(),
        LastRecordTime=last_record_time, LastRecordUId=last_record_uid,
        HasMore=has_more, Message='OK',
    )


def _log_sync(sync_type, table_name, user_name, device_id, count, status, duration_ms):
    log = SyncLog(
        sync_time=datetime.now(timezone.utc),
        sync_type=sync_type,
        table_name=table_name,
        user_name=user_name,
        device_id=device_id,
        record_count=count,
        status=status,
        duration_ms=duration_ms,
    )
    try:
        db.session.add(log)
        db.session.commit()
    except Exception:
        db.session.rollback()
        # 时间：2026-07-16 详细注释：同步日志写入失败不影响主业务响应，
        # 但必须记录堆栈；影响可观测性，保留原有最佳努力语义并消除无声失败。
        logger.exception(
            'Failed to persist sync log: type=%s table=%s user=%s',
            sync_type,
            table_name,
            user_name,
        )
