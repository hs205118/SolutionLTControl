from datetime import datetime, timezone
from extensions import db
from models.device import Device, DeviceStreamMeta, RelayIngressRecord
from .parser import parse_payload_hex
from .security import verify_signature


class RelayIngestService:
    def __init__(self, shared_secret: str):
        self._shared_secret = shared_secret

    def ingest(self, hardware_id: str, payload_hex: str, timestamp: str, signature: str):
        payload_bytes = bytes.fromhex(payload_hex) if payload_hex else b''
        if not verify_signature(payload_bytes, timestamp, signature, self._shared_secret):
            return False, 'signature verify failed', None

        parsed = parse_payload_hex(payload_hex)
        device = Device.query.filter_by(hardware_id=hardware_id, is_deleted=False).first()
        record = RelayIngressRecord(
            hardware_id=hardware_id,
            payload_hex=parsed.raw_hex,
            parse_ok=parsed.parse_ok,
            parse_message=parsed.message,
            device_id=device.id if device else None,
        )
        db.session.add(record)

        if device:
            stream_meta = DeviceStreamMeta.query.filter_by(device_id=device.id, is_deleted=False).first()
            if stream_meta:
                now = datetime.now(timezone.utc)
                stream_meta.last_data_time = now
                if not stream_meta.first_data_time:
                    stream_meta.first_data_time = now
                stream_meta.total_packets = (stream_meta.total_packets or 0) + 1

        db.session.commit()
        return True, 'ingested', record

