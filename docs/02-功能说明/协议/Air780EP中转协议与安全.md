# Air780EP Relay Protocol and Security Spec

> **文档状态**：当前有效  
> **评审日期**：2026-07-17  
> **适用范围**：LTControlServerPy + relay_simulator  
> **整理说明**：原根 docs 文档迁入。  

## Purpose
- Relay device forwards collector packets to server without user login interaction.
- Server maps relay hardware identity to account-bound business device.

## Roles
- `collector`: instrument producing 11-byte packets.
- `relay`: Air780EP DTU firmware bridge.
- `gateway`: `LTControlServerPy/api/relayIngest.py` + `gateway_ingest` services.

## Channel Strategy
- Uplink from relay to server: HTTPS POST first (`/api/relayIngest/upload`), with optional TCP/WebSocket upgrade later.
- Local relay input: serial or BLE passthrough from collector.

## Relay Upload Frame (JSON v1)
```json
{
  "HardwareId": "AIR780EP-IMEI-OR-SN",
  "Timestamp": "2026-05-22T14:12:20Z",
  "PayloadHex": "10080611000000000A0E2F",
  "Signature": "hex(hmac_sha256(secret, timestamp + '.' + payload_bytes))"
}
```

## Signature and Anti-Replay
- Secret:
  - Provisioned per relay batch or per device (`RELAY_SHARED_SECRET` baseline, future per-device secret table).
- Signature:
  - `HMAC_SHA256(secret, timestamp + '.' + payload_bytes)`.
- Anti-replay checks (gateway side):
  - `timestamp` must be within tolerance window (recommended ±120s).
  - Keep short-lived `(hardware_id, signature)` cache (TTL 5 minutes), reject duplicates.
  - Record reject reason for auditing.

## Data Validation
- `PayloadHex` must be valid hex string.
- For collector frames, expected packet length is 11 bytes.
- Checksum validation should follow parser rules before business write.

## Device Binding Rules
- Relay does not log in.
- User binds relay first via hardware id (`/api/deviceRegistry/bindRelay`).
- After binding:
  - incoming relay payloads attach to `business_device_id`.
  - `device_stream_meta` tracks continuous data timeline.

## Offline and Retry
- Relay local queue must persist unsent payload records:
  - fields: timestamp, payload, retry_count, last_error.
- Retry policy:
  - exponential backoff: 1s, 2s, 4s, ... max 5m.
  - discard only after max retention threshold is exceeded (default 7 days).

## Security Hardening Roadmap
1. Move from shared secret to per-device secret table.
2. Add server-issued short token bootstrap per relay registration.
3. Add optional payload encryption (AES-GCM):
   - key from relay secret derivation
   - nonce per message
4. Add gateway rate limiting by hardware id and source IP.
5. Add tamper alarms on repeated signature failures.

## Observability
- Log fields:
  - `hardware_id`, `business_device_id`, `recv_time`, `parse_ok`, `parse_message`.
- Metrics:
  - ingress qps, valid/invalid ratio, duplicate reject count, queue delay.
