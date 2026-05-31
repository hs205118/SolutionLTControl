from dataclasses import dataclass
from typing import Optional


@dataclass
class ParsedRelayPayload:
    raw_hex: str
    parse_ok: bool
    message: str


@dataclass
class ParsedMeasurement:
    raw_hex: str
    device_code: int
    unit_code: int
    value: float
    show_value: str
    decimal_places: int
    sign: int


def parse_payload_hex(payload_hex: str) -> ParsedRelayPayload:
    payload_hex = (payload_hex or '').strip().lower()
    if not payload_hex:
        return ParsedRelayPayload(raw_hex='', parse_ok=False, message='empty payload')
    try:
        bytes.fromhex(payload_hex)
    except ValueError:
        return ParsedRelayPayload(raw_hex=payload_hex, parse_ok=False, message='invalid hex payload')
    # 修改时间：2026-05-31  修改原因：协议要求上行帧需满足11字节格式与校验和，入库前做严格校验
    _measurement, err = parse_measurement(payload_hex)
    if err:
        return ParsedRelayPayload(raw_hex=payload_hex, parse_ok=False, message=err)
    return ParsedRelayPayload(raw_hex=payload_hex, parse_ok=True, message='ok')


def parse_measurement(payload_hex: str) -> tuple[Optional[ParsedMeasurement], str]:
    """Parse an 11-byte LT measurement packet into structured data.

    Returns (ParsedMeasurement, '') on success or (None, error_message) on failure.
    """
    payload_hex = (payload_hex or '').strip().lower()
    if len(payload_hex) != 22:
        return None, f'expected 22 hex chars (11 bytes), got {len(payload_hex)}'

    try:
        data = bytes.fromhex(payload_hex)
    except ValueError:
        return None, 'invalid hex characters'

    if data[0] != 0x10:
        return None, f'invalid header byte[0]: 0x{data[0]:02x}, expected 0x10'
    if data[1] != 0x08:
        return None, f'invalid header byte[1]: 0x{data[1]:02x}, expected 0x08'

    checksum = sum(data[1:10]) & 0xFF
    if checksum != data[10]:
        return None, f'checksum mismatch: computed 0x{checksum:02x}, got 0x{data[10]:02x}'

    device_code = data[2]
    unit_code = data[3]

    digits = []
    for i in range(4, 9):
        d = data[i]
        digits.append(0 if d == 0x0A else d)
    integer_value = 0
    for d in digits:
        integer_value = integer_value * 10 + d

    flag = data[9]
    decimal_places = flag % 5
    sign = -1 if flag >= 5 else 1

    if decimal_places > 0:
        value = sign * integer_value / (10 ** decimal_places)
    else:
        value = float(sign * integer_value)

    if decimal_places > 0:
        show_value = f'{value:.{decimal_places}f}'
    else:
        show_value = str(int(value))

    return ParsedMeasurement(
        raw_hex=payload_hex,
        device_code=device_code,
        unit_code=unit_code,
        value=value,
        show_value=show_value,
        decimal_places=decimal_places,
        sign=sign,
    ), ''

