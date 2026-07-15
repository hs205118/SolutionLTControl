from flask import Blueprint, request, jsonify, current_app
from gateway_ingest import RelayIngestService

relay_ingest_bp = Blueprint('relay_ingest', __name__)


@relay_ingest_bp.route('/upload', methods=['POST'])
def upload():
    # 修改时间：2026-07-14  修改原因：标明 HTTP 中转设备数据进入服务端的第一层边界。
    # Air780EP 等中转程序可把“硬件标识 + 原始 11 字节帧 hex + 时间戳 + HMAC 签名”
    # POST 到这里。Controller 只取字段和映射 HTTP 状态码；验签、解析、设备准入以及
    # SQLite/Redis/MySQL 的写入顺序全部在 RelayIngestService.ingest 中完成。
    data = request.get_json(silent=True) or {}
    hardware_id = (data.get('HardwareId') or '').strip()
    payload_hex = (data.get('PayloadHex') or '').strip()
    timestamp = (data.get('Timestamp') or '').strip()
    signature = (data.get('Signature') or '').strip()

    if not hardware_id or not payload_hex or not timestamp or not signature:
        # 修改时间：2026-05-31  修改原因：参数缺失应返回 400，避免客户端将失败误判为成功请求
        return jsonify(Success=False, Message='HardwareId/PayloadHex/Timestamp/Signature required'), 400

    service = RelayIngestService(current_app.config.get('RELAY_SHARED_SECRET', ''))
    ok, message, record = service.ingest(
        hardware_id=hardware_id,
        payload_hex=payload_hex,
        timestamp=timestamp,
        signature=signature,
    )
    if not ok:
        # 修改时间：2026-05-31  修改原因：区分鉴权失败与业务校验失败，便于客户端按状态码处理
        if message in ('signature verify failed', 'timestamp out of tolerance', 'replay detected'):
            return jsonify(Success=False, Message=message), 401
        if message.startswith('Device activation has expired'):
            return jsonify(Success=False, Message=message, Code='DEVICE_MEMBERSHIP_EXPIRED'), 403
        if message.startswith('Device is not activated'):
            return jsonify(Success=False, Message=message, Code='DEVICE_MEMBERSHIP_REQUIRED'), 403
        if message.startswith('Upload too frequent'):
            return jsonify(Success=False, Message=message, Code='RATE_LIMITED'), 429
        if message in ('writer busy; retry upload', 'coordination unavailable; retry upload'):
            response = jsonify(Success=False, Message=message, Code='WRITER_BUSY')
            response.headers['Retry-After'] = '1'
            return response, 503
        return jsonify(Success=False, Message=message), 400
    return jsonify(Success=True, Message=message, Data={'RecordUid': record.uid if record else None})
