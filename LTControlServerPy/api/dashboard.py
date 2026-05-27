import json
import time
from datetime import datetime, timezone
from flask import Blueprint, jsonify, g, request, render_template, render_template_string, Response, stream_with_context
from models.device import DeviceBinding, DeviceStreamMeta, Device, RelayIngressRecord
from utils import jwt_required
# 修改时间：2026-05-27  修改原因：引入协议解析器，让看板显示解析后的测量值
from gateway_ingest.parser import parse_measurement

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
    # 修改时间：2026-05-27  修改原因：大幅改进看板UI，显示解析后测量值、实时统计卡片、彩色状态
    title = request.args.get('title', 'MeterHelper 数据看板')
    html = r"""
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>{{ title }}</title>
  <style>
    :root {
      --bg: #0f172a; --card: #1e293b; --border: #334155;
      --accent: #3b82f6; --success: #22c55e; --warn: #f59e0b;
      --error: #ef4444; --text: #e2e8f0; --muted: #94a3b8;
      --mono: 'Consolas', 'Courier New', monospace;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body { font-family: 'Segoe UI', Arial, sans-serif; background: var(--bg); color: var(--text); min-height: 100vh; }
    .topbar { background: var(--accent); padding: 12px 24px; display: flex; align-items: center; justify-content: space-between; }
    .topbar h1 { font-size: 18px; font-weight: 700; color: #fff; }
    .topbar .meta { font-size: 12px; color: #bfdbfe; }
    .container { padding: 20px 24px; }
    .stat-row { display: flex; gap: 16px; flex-wrap: wrap; margin-bottom: 20px; }
    .stat-card { flex: 1; min-width: 160px; background: var(--card); border-radius: 10px; padding: 16px 20px;
                 border: 1px solid var(--border); }
    .stat-card .label { font-size: 11px; color: var(--muted); text-transform: uppercase; letter-spacing: .05em; }
    .stat-card .value { font-size: 28px; font-weight: 700; color: var(--accent); margin-top: 4px; }
    .stat-card .value.green { color: var(--success); }
    .stat-card .value.amber { color: var(--warn); }
    .section { background: var(--card); border-radius: 10px; padding: 16px 20px;
               border: 1px solid var(--border); margin-bottom: 20px; }
    .section h2 { font-size: 14px; color: var(--muted); margin-bottom: 12px; text-transform: uppercase; letter-spacing: .05em; }
    table { width: 100%; border-collapse: collapse; font-size: 13px; }
    th { color: var(--muted); font-size: 11px; text-transform: uppercase; letter-spacing: .04em;
         text-align: left; padding: 6px 10px; border-bottom: 1px solid var(--border); }
    td { padding: 8px 10px; border-bottom: 1px solid #1e293b; }
    tr:hover td { background: #263248; }
    .mono { font-family: var(--mono); font-size: 12px; }
    .badge { display: inline-block; padding: 2px 8px; border-radius: 4px; font-size: 11px; font-weight: 600; }
    .badge-ok   { background: #14532d; color: var(--success); }
    .badge-fail { background: #450a0a; color: var(--error); }
    .val-display { font-family: var(--mono); font-size: 14px; font-weight: 700; color: #38bdf8; }
    #conn-dot { display: inline-block; width: 8px; height: 8px; border-radius: 50%;
                background: var(--warn); margin-right: 6px; }
    #conn-dot.live { background: var(--success); }
    .ts-cell { color: var(--muted); font-size: 11px; font-family: var(--mono); white-space: nowrap; }
    .hw-cell  { color: #f0abfc; font-family: var(--mono); font-size: 12px; }
    .bid-cell { color: #93c5fd; font-family: var(--mono); font-size: 12px; }
  </style>
</head>
<body>
  <div class="topbar">
    <h1>⚡ {{ title }}</h1>
    <span class="meta"><span id="conn-dot"></span><span id="conn-txt">连接中…</span></span>
  </div>
  <div class="container">
    <div class="stat-row">
      <div class="stat-card">
        <div class="label">设备总数</div>
        <div class="value green" id="s-devices">-</div>
      </div>
      <div class="stat-card">
        <div class="label">数据包总数</div>
        <div class="value" id="s-records">-</div>
      </div>
      <div class="stat-card">
        <div class="label">成功解析</div>
        <div class="value green" id="s-parsed">-</div>
      </div>
      <div class="stat-card">
        <div class="label">服务器时间</div>
        <div class="value amber" style="font-size:16px;" id="s-time">-</div>
      </div>
    </div>

    <div class="section">
      <h2>最近数据包（实时刷新）</h2>
      <table>
        <thead>
          <tr>
            <th>接收时间</th>
            <th>硬件ID</th>
            <th>设备ID</th>
            <th>测量值</th>
            <th>设备码</th>
            <th>单位码</th>
            <th>状态</th>
            <th>原始HEX</th>
          </tr>
        </thead>
        <tbody id="rows"></tbody>
      </table>
    </div>
  </div>

  <script>
    function esc(v) {
      if (v === null || v === undefined) return '-';
      return String(v).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
    }
    function fmtTime(iso) {
      if (!iso) return '-';
      try {
        const d = new Date(iso);
        return d.toLocaleTimeString('zh-CN', {hour12: false}) + '.' +
               String(d.getMilliseconds()).padStart(3,'0');
      } catch { return iso; }
    }
    let parsedCount = 0;

    function render(data) {
      const s = data.summary || {};
      document.getElementById('s-devices').textContent = s.deviceCount ?? '-';
      document.getElementById('s-records').textContent = s.recordCount ?? '-';
      document.getElementById('s-time').textContent = fmtTime(s.serverTime);

      const rows = data.rows || [];
      parsedCount = rows.filter(r => r.parseOk).length;
      document.getElementById('s-parsed').textContent = parsedCount + ' / ' + rows.length;

      const html = rows.map(r => {
        const valStr = r.showValue ? `<span class="val-display">${esc(r.showValue)}</span>` : '-';
        const devCode = r.deviceCode != null ? '0x' + r.deviceCode.toString(16).toUpperCase().padStart(2,'0') : '-';
        const unitCode = r.unitCode != null ? '0x' + r.unitCode.toString(16).toUpperCase().padStart(2,'0') : '-';
        const badge = r.parseOk
          ? '<span class="badge badge-ok">✓ 解析成功</span>'
          : '<span class="badge badge-fail">✗ 解析失败</span>';
        return `<tr>
          <td class="ts-cell">${fmtTime(r.recvTime)}</td>
          <td class="hw-cell">${esc(r.hardwareId)}</td>
          <td class="bid-cell">${esc(r.businessDeviceId)}</td>
          <td>${valStr}</td>
          <td class="mono">${devCode}</td>
          <td class="mono">${unitCode}</td>
          <td>${badge}</td>
          <td class="mono" style="font-size:11px;color:#64748b;">${esc(r.payloadHex)}</td>
        </tr>`;
      }).join('');
      document.getElementById('rows').innerHTML = html || `<tr><td colspan="8" style="color:var(--muted);text-align:center;padding:24px;">暂无数据</td></tr>`;
    }

    const dot = document.getElementById('conn-dot');
    const txt = document.getElementById('conn-txt');
    const evt = new EventSource('/api/dashboard/stream');
    evt.onopen = function() {
      dot.classList.add('live');
      txt.textContent = '实时连接';
    };
    evt.onmessage = function(e) {
      try { render(JSON.parse(e.data)); } catch(err) { console.error('parse failed', err); }
    };
    evt.onerror = function() {
      dot.classList.remove('live');
      txt.textContent = '重连中…';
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
    # 修改时间：2026-05-27  修改原因：增加解析后的测量值字段（showValue/deviceCode/unitCode）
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
        # 尝试在线解析测量值
        show_value  = None
        device_code = None
        unit_code   = None
        if row.parse_ok and row.payload_hex:
            m, _ = parse_measurement(row.payload_hex)
            if m:
                show_value  = m.show_value
                device_code = m.device_code
                unit_code   = m.unit_code
        out.append(
            {
                'recvTime':         row.recv_time.isoformat() if row.recv_time else None,
                'hardwareId':       row.hardware_id,
                'businessDeviceId': business_device_id,
                'parseOk':          row.parse_ok,
                'payloadHex':       row.payload_hex,
                'showValue':        show_value,
                'deviceCode':       device_code,
                'unitCode':         unit_code,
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


# 修改时间：2026-05-28  修改原因：新增登录页、多设备总览页和用户专属SSE流

@dashboard_bp.route('/login', methods=['GET'])
def dashboard_login_page():
    return render_template('dashboard_login.html')


@dashboard_bp.route('/overview', methods=['GET'])
def dashboard_overview_page():
    return render_template('dashboard_overview.html')


@dashboard_bp.route('/userstream', methods=['GET'])
@jwt_required
def user_stream():
    """用户专属SSE流：只推送该用户绑定设备的实时数据。"""
    user_id = g.jwt_user_id  # 在流开始前捕获，避免 g 在生成器中失效

    @stream_with_context
    def event_stream():
        while True:
            try:
                bindings = DeviceBinding.query.filter_by(
                    user_id=user_id, is_deleted=False
                ).all()
                now = datetime.now(timezone.utc)
                devices = []
                for binding in bindings:
                    device = binding.device
                    if not device or device.is_deleted:
                        continue
                    stream_meta = DeviceStreamMeta.query.filter_by(
                        device_id=device.id, is_deleted=False
                    ).first()
                    latest_record = (
                        RelayIngressRecord.query
                        .filter_by(device_id=device.id, is_deleted=False)
                        .order_by(RelayIngressRecord.recv_time.desc())
                        .first()
                    )
                    show_value = None
                    last_data_time = stream_meta.last_data_time if stream_meta else None
                    if latest_record:
                        if not last_data_time:
                            last_data_time = latest_record.recv_time
                        if latest_record.parse_ok and latest_record.payload_hex:
                            m, _ = parse_measurement(latest_record.payload_hex)
                            if m:
                                show_value = m.show_value
                    # 统一时区
                    if last_data_time and last_data_time.tzinfo is None:
                        last_data_time = last_data_time.replace(tzinfo=timezone.utc)
                    is_online = bool(
                        last_data_time and
                        (now - last_data_time).total_seconds() < 60
                    )
                    devices.append({
                        'businessDeviceId': device.business_device_id,
                        'name': device.name,
                        'hardwareId': device.hardware_id,
                        'sourceType': device.source_type,
                        'isOnline': is_online,
                        'lastDataTime': last_data_time.isoformat() if last_data_time else None,
                        'showValue': show_value,
                        'totalPackets': stream_meta.total_packets if stream_meta else 0,
                    })
                data = {
                    'devices': devices,
                    'serverTime': now.isoformat(),
                    'userId': user_id,
                }
                yield f"data: {json.dumps(data, ensure_ascii=False)}\n\n"
            except Exception:
                pass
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

