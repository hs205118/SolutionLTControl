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
        return jsonify(Success=False, Message='HardwareId/PayloadHex/Timestamp/Signature required')

    service = RelayIngestService(current_app.config.get('RELAY_SHARED_SECRET', ''))
    ok, message, record = service.ingest(
        hardware_id=hardware_id,
        payload_hex=payload_hex,
        timestamp=timestamp,
        signature=signature,
    )
    if not ok:
        return jsonify(Success=False, Message=message), 400
    return jsonify(Success=True, Message=message, Data={'RecordUid': record.uid if record else None})

