from flask import Blueprint, request, jsonify, current_app
from gateway_ingest import RelayIngestService

relay_ingest_bp = Blueprint('relay_ingest', __name__)


@relay_ingest_bp.route('/upload', methods=['POST'])
def upload():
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
        if message in ('尚未激活会员，无法提交数据，请前往服务器激活会员', '会员已过期，无法提交数据，请前往服务器续费激活'):
            return jsonify(Success=False, Message=message, Code='MEMBERSHIP_REQUIRED'), 403
        return jsonify(Success=False, Message=message), 400
    return jsonify(Success=True, Message=message, Data={'RecordUid': record.uid if record else None})

