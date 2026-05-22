from dataclasses import dataclass


@dataclass
class ParsedRelayPayload:
    raw_hex: str
    parse_ok: bool
    message: str


def parse_payload_hex(payload_hex: str) -> ParsedRelayPayload:
    payload_hex = (payload_hex or '').strip().lower()
    if not payload_hex:
        return ParsedRelayPayload(raw_hex='', parse_ok=False, message='empty payload')
    try:
        bytes.fromhex(payload_hex)
    except ValueError:
        return ParsedRelayPayload(raw_hex=payload_hex, parse_ok=False, message='invalid hex payload')
    return ParsedRelayPayload(raw_hex=payload_hex, parse_ok=True, message='ok')

