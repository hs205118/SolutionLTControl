# Relay Device Simulator

Reads 11-byte protocol frames from a virtual serial port (sent by CollectorSimulator) and forwards them to the Flask gateway server via HTTP POST with HMAC-SHA256 signature.

## Prerequisites

- Python 3.8+
- Virtual COM port pair (e.g. [com0com](https://sourceforge.net/projects/com0com/) on Windows)

## Setup

1. Install com0com and create a virtual port pair (e.g. COM3 <-> COM4).
2. Install dependencies:
   ```
   pip install -r requirements.txt
   ```

## Usage

```
python relay_simulator.py --port COM4 --baud 9600 --server http://localhost:6688 --hardware-id SIM-RELAY-001 --secret replace-this-relay-secret --verbose
```

### Synthetic Stress Mode (No Serial Device Required)

```bash
python relay_simulator.py --mode synthetic --server http://localhost:6688 --hardware-id STRESS-001 --secret replace-this-relay-secret --duration-sec 120 --interval-ms 20
```

This mode continuously builds valid 11-byte frames in-memory and posts them to the server.
At the end it prints throughput/loss summary and a machine-readable line:

```text
SUMMARY_JSON:{...}
```

### Arguments

| Argument | Default | Description |
|---|---|---|
| `--port` | COM4 | Serial port to read from |
| `--baud` | 9600 | Baud rate |
| `--server` | http://localhost:6688 | Flask server URL |
| `--hardware-id` | SIM-RELAY-001 | Simulated device IMEI / hardware ID |
| `--secret` | replace-this-relay-secret | HMAC shared secret (must match server) |
| `--verbose` | off | Print detailed frame and request logs |
| `--mode` | serial | `serial` or `synthetic` |
| `--duration-sec` | 60 | Synthetic mode duration |
| `--interval-ms` | 50 | Synthetic mode send interval |
| `--min-integer` | 100 | Synthetic mode min integer payload value |
| `--max-integer` | 9999 | Synthetic mode max integer payload value |
| `--decimal-places` | 2 | Synthetic mode decimal places |
| `--random-sign` | off | Synthetic mode random +/- sign |

## Data Flow

```
CollectorSimulator --[COM3]--> [COM4]--> RelaySimulator --HTTP POST--> Flask Server
```

The simulator continuously scans for valid 11-byte frames (header 0x10 0x08, checksum validated), then POSTs each frame as hex to `/api/relayIngest/upload` with an HMAC-SHA256 signature for authentication.
