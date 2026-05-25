import json
import time
from datetime import datetime, timezone
from flask import Blueprint, jsonify, g, request, render_template, render_template_string, Response, stream_with_context
from models.device import DeviceBinding, DeviceStreamMeta, Device, RelayIngressRecord
from utils import jwt_required

dashboard_bp = Blueprint('dashboard', __name__)


@dashboard_bp.route('/streams', methods=['GET'])
@jwt_required
def stream_overview():
    bindings = DeviceBinding.query.filter_by(user_id=g.jwt_user_id, is_deleted=False).all()
    items = []
    for binding in bindings:
        device = binding.device
        if not device or device.is_deleted:
            continue
        stream = DeviceStreamMeta.query.filter_by(device_id=device.id, is_deleted=False).first()
        items.append(
            {
                'BusinessDeviceId': device.business_device_id,
                'Name': device.name,
                'SourceType': device.source_type,
                'LastDataTime': stream.last_data_time.isoformat() if stream and stream.last_data_time else None,
                'TotalPackets': stream.total_packets if stream else 0,
            }
        )
    return jsonify(Success=True, Message='ok', Data=items)


@dashboard_bp.route('/board', methods=['GET'])
def dashboard_board():
    title = request.args.get('title', 'MeterHelper Dashboard')
    html = """
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>{{ title }}</title>
  <style>
    body { font-family: Arial, sans-serif; margin: 24px; background: #f5f6fa; color: #222; }
    .card { background: #fff; border-radius: 12px; padding: 16px; box-shadow: 0 2px 6px rgba(0,0,0,0.08); margin-bottom: 14px; }
    .hint { color: #666; margin-top: 8px; }
    table { width: 100%; border-collapse: collapse; }
    th, td { border-bottom: 1px solid #eee; text-align: left; padding: 8px; font-size: 13px; }
    .mono { font-family: Consolas, monospace; }
  </style>
</head>
<body>
  <div class="card">
    <h2>{{ title }}</h2>
    <p>Realtime board is connected via SSE.</p>
    <p class="hint">This page auto-refreshes summary and latest relay packets every 2 seconds.</p>
  </div>
  <div class="card">
    <h3>Summary</h3>
    <div id="summary">Loading...</div>
  </div>
  <div class="card">
    <h3>Latest Relay Packets</h3>
    <table>
      <thead>
        <tr>
          <th>Time</th>
          <th>HardwareId</th>
          <th>BusinessDeviceId</th>
          <th>Parse</th>
          <th>PayloadHex</th>
        </tr>
      </thead>
      <tbody id="rows"></tbody>
    </table>
  </div>
  <script>
    function esc(v) {
      if (v === null || v === undefined) return "";
      return String(v).replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;");
    }
    function render(data) {
      const summary = data.summary || {};
      document.getElementById("summary").innerHTML =
        `devices=${esc(summary.deviceCount || 0)}, records=${esc(summary.recordCount || 0)}, serverTime=${esc(summary.serverTime || "-")}`;
      const rows = data.rows || [];
      const html = rows.map(r => `
        <tr>
          <td>${esc(r.recvTime || "-")}</td>
          <td class="mono">${esc(r.hardwareId || "-")}</td>
          <td class="mono">${esc(r.businessDeviceId || "-")}</td>
          <td>${r.parseOk ? "ok" : "fail"}</td>
          <td class="mono">${esc(r.payloadHex || "-")}</td>
        </tr>
      `).join("");
      document.getElementById("rows").innerHTML = html || `<tr><td colspan="5">no data</td></tr>`;
    }
    const evt = new EventSource("/api/dashboard/stream");
    evt.onmessage = function(event) {
      try {
        const data = JSON.parse(event.data);
        render(data);
      } catch (err) {
        console.error("parse stream failed", err);
      }
    };
    evt.onerror = function() {
      console.warn("dashboard stream disconnected, browser will retry automatically");
    };
  </script>
</body>
</html>
"""
    return render_template_string(html, title=title)


@dashboard_bp.route('/latest', methods=['GET'])
def latest():
    limit = max(1, min(int(request.args.get('limit', 50)), 200))
    rows = _get_latest_rows(limit=limit)
    payload = {
        'Success': True,
        'Message': 'ok',
        'Data': {
            'summary': _get_summary(),
            'rows': rows,
        },
    }
    return jsonify(payload)


@dashboard_bp.route('/stream', methods=['GET'])
def stream():
    @stream_with_context
    def event_stream():
        while True:
            data = {
                'summary': _get_summary(),
                'rows': _get_latest_rows(limit=20),
            }
            yield f"data: {json.dumps(data, ensure_ascii=False)}\n\n"
            time.sleep(2)

    return Response(
        event_stream(),
        mimetype='text/event-stream',
        headers={
            'Cache-Control': 'no-cache',
            'X-Accel-Buffering': 'no',
            'Connection': 'keep-alive',
        },
    )


def _get_summary():
    return {
        'deviceCount': Device.query.filter_by(is_deleted=False).count(),
        'recordCount': RelayIngressRecord.query.filter_by(is_deleted=False).count(),
        'serverTime': datetime.now(timezone.utc).isoformat(),
    }


def _get_latest_rows(limit: int):
    rows = (
        RelayIngressRecord.query.filter_by(is_deleted=False)
        .order_by(RelayIngressRecord.recv_time.desc())
        .limit(limit)
        .all()
    )
    out = []
    for row in rows:
        business_device_id = None
        if row.device:
            business_device_id = row.device.business_device_id
        out.append(
            {
                'recvTime': row.recv_time.isoformat() if row.recv_time else None,
                'hardwareId': row.hardware_id,
                'businessDeviceId': business_device_id,
                'parseOk': row.parse_ok,
                'payloadHex': row.payload_hex,
            }
        )
    return out


@dashboard_bp.route('/devices', methods=['GET'])
def dashboard_devices_page():
    return render_template('dashboard_devices.html')


@dashboard_bp.route('/device/<business_device_id>', methods=['GET'])
def dashboard_device_detail_page(business_device_id):
    return render_template('dashboard_device_detail.html', business_device_id=business_device_id)


@dashboard_bp.route('/activate', methods=['GET'])
def dashboard_activate_page():
    return render_template('dashboard_activate.html')


@dashboard_bp.route('/payment', methods=['GET'])
def dashboard_payment_page():
    return render_template('dashboard_payment.html')

