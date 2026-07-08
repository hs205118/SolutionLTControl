import json
import time
from datetime import datetime, timezone
from flask import Blueprint, jsonify, g, request, render_template, render_template_string, Response, current_app, stream_with_context, redirect, url_for
from flask_login import login_user
from dashboard.live_cache import get_live_session, latest_live_packet
from dashboard.realtime import get_user_revision, wait_for_user_update
from models.device import DeviceBinding, DeviceStreamMeta, Device, RelayIngressRecord
from models.measurement import MeasurementData
from models.user import User
from utils import jwt_required
# 修改时间：2026-06-01  修改原因：恢复被损坏的解析器导入，避免 dashboard latest/userstream 因 NameError 失败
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
    # 娣囶喗鏁奸弮鍫曟？閿?026-05-27  娣囶喗鏁奸崢鐔锋礈閿涙艾銇囬獮鍛暭鏉╂稓婀呴弶绺怚閿涘本妯夌粈楦啃掗弸鎰倵濞村鍣洪崐绗衡偓浣哥杽閺冨墎绮虹拋鈥冲幢閻楀洢鈧礁鍍甸懝鑼Ц閹?
    title = request.args.get('title', 'MeterHelper 閺佺増宓侀惇瀣緲')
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
    <h1>閳?{{ title }}</h1>
    <span class="meta"><span id="conn-dot"></span><span id="conn-txt">鏉╃偞甯存稉顓涒偓?/span></span>
  </div>
  <div class="container">
    <div class="stat-row">
      <div class="stat-card">
        <div class="label">鐠佹儳顦幀缁樻殶</div>
        <div class="value green" id="s-devices">-</div>
      </div>
      <div class="stat-card">
        <div class="label">閺佺増宓侀崠鍛偓缁樻殶</div>
        <div class="value" id="s-records">-</div>
      </div>
      <div class="stat-card">
        <div class="label">閹存劕濮涚憴锝嗙€?/div>
        <div class="value green" id="s-parsed">-</div>
      </div>
      <div class="stat-card">
        <div class="label">閺堝秴濮熼崳銊︽闂?/div>
        <div class="value amber" style="font-size:16px;" id="s-time">-</div>
      </div>
    </div>

    <div class="section">
      <h2>閺堚偓鏉╂垶鏆熼幑顔煎瘶閿涘牆鐤勯弮璺哄煕閺傚府绱?/h2>
      <table>
        <thead>
          <tr>
            <th>閹恒儲鏁归弮鍫曟？</th>
            <th>绾兛娆D</th>
            <th>鐠佹儳顦琁D</th>
            <th>濞村鍣洪崐?/th>
            <th>鐠佹儳顦惍?/th>
            <th>閸楁洑缍呴惍?/th>
            <th>閻樿埖鈧?/th>
            <th>閸樼喎顫怘EX</th>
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
          ? '<span class="badge badge-ok">閴?鐟欙絾鐎介幋鎰</span>'
          : '<span class="badge badge-fail">閴?鐟欙絾鐎芥径杈Е</span>';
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
      document.getElementById('rows').innerHTML = html || `<tr><td colspan="8" style="color:var(--muted);text-align:center;padding:24px;">閺嗗倹妫ら弫鐗堝祦</td></tr>`;
    }

    const dot = document.getElementById('conn-dot');
    const txt = document.getElementById('conn-txt');
    const evt = new EventSource('/api/dashboard/stream');
    evt.onopen = function() {
      dot.classList.add('live');
      txt.textContent = '鐎圭偞妞傛潻鐐村复';
    };
    evt.onmessage = function(e) {
      try { render(JSON.parse(e.data)); } catch(err) { console.error('parse failed', err); }
    };
    evt.onerror = function() {
      dot.classList.remove('live');
      txt.textContent = '闁插秷绻涙稉顓涒偓?;
    };
  </script>
</body>
</html>
"""
    return render_template_string(html, title=title)


@dashboard_bp.route('/latest', methods=['GET'])
def latest():
  # 淇敼鏃堕棿锛?026-05-31  淇敼鍘熷洜锛氶伩鍏?limit 闈炴硶鍊煎鑷?500
  try:
    limit = max(1, min(int(request.args.get('limit', 50)), 200))
  except ValueError:
    return jsonify(Success=False, Message='invalid limit'), 400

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
    # 娣囶喗鏁奸弮鍫曟？閿?026-05-27  娣囶喗鏁奸崢鐔锋礈閿涙艾顤冮崝鐘盒掗弸鎰倵閻ㄥ嫭绁撮柌蹇撯偓鐓庣摟濞堢绱檚howValue/deviceCode/unitCode閿?
    out = []
    for device in Device.query.filter_by(is_deleted=False).all():
        live_session = get_live_session(device.id)
        live_latest = latest_live_packet(live_session) if live_session else None
        if not live_latest:
            continue
        out.append({
            'recvTime': live_latest.get('TimeIso') or live_session.get('UpdatedAt'),
            'hardwareId': device.hardware_id or '',
            'businessDeviceId': device.business_device_id,
            'parseOk': True,
            'payloadHex': live_latest.get('PayloadHex'),
            'showValue': live_latest.get('ShowValue'),
            'deviceCode': live_latest.get('DeviceCode'),
            'unitCode': live_latest.get('UnitCode'),
        })
    rows = (
        RelayIngressRecord.query.filter_by(is_deleted=False)
        .order_by(RelayIngressRecord.recv_time.desc())
        .limit(limit)
        .all()
    )
    for row in rows:
        business_device_id = None
        if row.device:
            business_device_id = row.device.business_device_id
        # 鐏忔繆鐦崷銊у殠鐟欙絾鐎藉ù瀣櫤閸?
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
    return sorted(out, key=lambda item: item.get('recvTime') or '', reverse=True)[:limit]


@dashboard_bp.route('/devices', methods=['GET'])
def dashboard_devices_page():
    return render_template('dashboard_devices.html')


@dashboard_bp.route('/device/<business_device_id>', methods=['GET'])
def dashboard_device_detail_page(business_device_id):
    return render_template('dashboard_device_detail.html', business_device_id=business_device_id)


@dashboard_bp.route('/activate', methods=['GET'])
def dashboard_activate_page():
  # 淇敼鏃堕棿锛?026-05-31  淇敼鍘熷洜锛氭縺娲诲叆鍙ｅ苟鍏ュ乏渚ц彍鍗曞悗鍙帮紝閬垮厤鐙珛绔欑偣椤甸潰鍒嗗弶
  return redirect(url_for('admin.membership_user_center'))


@dashboard_bp.route('/payment', methods=['GET'])
def dashboard_payment_page():
  # 淇敼鏃堕棿锛?026-05-31  淇敼鍘熷洜锛氭敮浠樺叆鍙ｅ苟鍏ュ乏渚ц彍鍗曞悗鍙帮紝閬垮厤鐙珛绔欑偣椤甸潰鍒嗗弶
  return redirect(url_for('admin.membership_user_center'))


# 娣囶喗鏁奸弮鍫曟？閿?026-05-28  娣囶喗鏁奸崢鐔锋礈閿涙碍鏌婃晶鐐垫瑜版洟銆夐妴浣割樋鐠佹儳顦幀鏄忣潔妞ら潧鎷伴悽銊﹀煕娑撴挸鐫楽SE濞?
@dashboard_bp.route('/login', methods=['GET'])
def dashboard_login_page():
  # 淇敼鏃堕棿锛?026-05-31  淇敼鍘熷洜锛氱粺涓€浣跨敤鐜版湁鍚庡彴鐧诲綍椤碉紝涓嶅啀鎻愪緵鐙珛 dashboard 鐧诲綍绔欑偣
  return redirect(url_for('admin.login', next=url_for('admin.membership_user_center')))


@dashboard_bp.route('/overview', methods=['GET'])
def dashboard_overview_page():
    return render_template('dashboard_overview.html')


# 修改时间：2026-06-03  修改原因：抽取 WPF token 桥接鉴权，供多个内嵌页面入口复用
def _authenticate_wpf_embed_token(token: str):
    if not token:
        return None, 'not_logged_in'
    try:
        from utils import decode_jwt
        import jwt as _jwt
        payload = decode_jwt(token)
        user_id = int(payload['sub'])
        host_user = User.query.filter_by(id=user_id, is_deleted=False).first()
        if not host_user:
            return None, 'token_invalid'
        login_user(host_user, remember=False, force=True)
        return host_user, None
    except _jwt.ExpiredSignatureError:
        return None, 'token_expired'
    except Exception:
        return None, 'token_invalid'


def _wpf_embed_auth_error_response(auth_error: str):
    if auth_error == 'not_logged_in':
        msg = 'Please log in first'
        hint = 'Sign in from the host application before opening the dashboard.'
    elif auth_error == 'token_expired':
        msg = 'Login expired, please sign in again'
        hint = 'The host application token expired. Refresh the session and reopen the dashboard.'
    else:
        msg = 'Invalid login state'
        hint = 'The embedded token is invalid. Please sign in again from the host application.'
    not_logged_html = (
        '<!DOCTYPE html>'
        '<html lang="zh-CN"><head><meta charset="utf-8"/>'
        '<style>'
        'body{font-family:"Segoe UI",Arial,sans-serif;background:#f8fafc;'
        'display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0;}'
        '.box{text-align:center;color:#64748b;}'
        '.icon{font-size:48px;margin-bottom:16px;}'
        '.msg{font-size:15px;}'
        '.hint{font-size:12px;margin-top:8px;color:#94a3b8;}'
        '</style></head>'
        '<body><div class="box">'
        '<div class="icon">&#128274;</div>'
        f'<div class="msg">{msg}</div>'
        f'<div class="hint">{hint}</div>'
        '</div></body></html>'
    )
    return not_logged_html, 200, {'Content-Type': 'text/html; charset=utf-8'}


# 修改时间：2026-06-01  修改原因：为 WPF/移动宿主补充基于 JWT 的网站会员中心桥接入口，避免再手动走后台登录页
@dashboard_bp.route('/user-center', methods=['GET'])
def dashboard_user_center_page():
  token = request.args.get('token', '').strip()
  if not token:
    return redirect(url_for('dashboard.dashboard_login_page'))

  _, auth_error = _authenticate_wpf_embed_token(token)
  if auth_error:
    return redirect(url_for('dashboard.dashboard_login_page'))
  return redirect(url_for('admin.membership_user_center', embed=1))


# 修改时间：2026-06-12  修改原因：WPF 内嵌设备管理页已合并到数据看板，旧桥接入口跳转到统一看板
@dashboard_bp.route('/wpf-device-bindings', methods=['GET'])
def dashboard_wpf_device_bindings_page():
    token = request.args.get('token', '').strip()
    _, auth_error = _authenticate_wpf_embed_token(token)
    if auth_error:
        return _wpf_embed_auth_error_response(auth_error)
    return redirect(url_for('admin.monitor_board_page', embed=1))


# 修改时间：2026-06-12  修改原因：WPF 内嵌共享邀请页已合并到数据看板，旧桥接入口跳转到统一看板
@dashboard_bp.route('/wpf-share-invitations', methods=['GET'])
def dashboard_wpf_share_invitations_page():
    token = request.args.get('token', '').strip()
    _, auth_error = _authenticate_wpf_embed_token(token)
    if auth_error:
        return _wpf_embed_auth_error_response(auth_error)
    return redirect(url_for('admin.monitor_board_page', embed=1))

# 修改时间：2026-06-01  修改原因：恢复被损坏的 WPF 看板路由装饰器，确保 /api/dashboard/wpf 正常注册
@dashboard_bp.route('/wpf', methods=['GET'])
def dashboard_wpf_page():
    """WPF embedded dashboard: validates token and shows user device data in real time."""
    token = request.args.get('token', '').strip()

    host_user = None
    user_name = None
    user_code = None
    auth_error = None
    if not token:
        auth_error = 'not_logged_in'
    else:
        try:
            from utils import decode_jwt
            import jwt as _jwt
            payload = decode_jwt(token)
            user_id = int(payload['sub'])
            host_user = User.query.filter_by(id=user_id, is_deleted=False).first()
            if not host_user:
                auth_error = 'token_invalid'
                token = ''
            else:
                # 修改时间：2026-06-01  修改原因：WPF 入口改为 token 桥接到数据看板，复用同一套实时页面
                login_user(host_user, remember=False, force=True)
            user_name = payload.get('name') or payload.get('code') or '鐢ㄦ埛'
            user_code = payload.get('code') or ''
        except _jwt.ExpiredSignatureError:
            # 淇敼鏃堕棿锛?026-05-29  淇敼鍘熷洜锛氬尯鍒?token 杩囨湡鍜?token 鏃犳晥涓ょ鎯呭喌
            auth_error = 'token_expired'
            token = ''
        except Exception:
            auth_error = 'token_invalid'
            token = ''

    if auth_error:
      if auth_error == 'not_logged_in':
        msg = 'Please log in first'
        hint = 'Sign in from the host application before opening the dashboard.'
      elif auth_error == 'token_expired':
        msg = 'Login expired, please sign in again'
        hint = 'The host application token expired. Refresh the session and reopen the dashboard.'
      else:
        msg = 'Invalid login state'
        hint = 'The embedded token is invalid. Please sign in again from the host application.'
      not_logged_html = (
        '<!DOCTYPE html>'
        '<html lang="zh-CN"><head><meta charset="utf-8"/>'
        '<style>'
        'body{font-family:"Segoe UI",Arial,sans-serif;background:#f8fafc;'
        'display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0;}'
        '.box{text-align:center;color:#64748b;}'
        '.icon{font-size:48px;margin-bottom:16px;}'
        '.msg{font-size:15px;}'
        '.hint{font-size:12px;margin-top:8px;color:#94a3b8;}'
        '</style></head>'
        '<body><div class="box">'
        '<div class="icon">&#128274;</div>'
        f'<div class="msg">{msg}</div>'
        f'<div class="hint">{hint}</div>'
        '</div></body></html>'
      )
      return not_logged_html, 200, {'Content-Type': 'text/html; charset=utf-8'}

    # 修改时间：2026-06-01  修改原因：WPF 端沿用数据看板页面，避免双份页面维护导致体验不一致
    return redirect(url_for('admin.monitor_board_page', embed='1', platform='wpf'))

    wpf_html = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width,initial-scale=1"/>
  <title>璁惧鐪嬫澘</title>
  <style>
    :root {
      --bg: #f8fafc; --card: #ffffff; --border: #e2e8f0;
      --accent: #2563eb; --success: #22c55e; --warn: #f59e0b;
      --error: #ef4444; --text: #1e293b; --muted: #64748b;
      --mono: 'Consolas','Courier New',monospace;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body { font-family: 'Segoe UI',Arial,sans-serif; background: var(--bg);
           color: var(--text); min-height: 100vh; padding: 12px 16px; }
    .userbar { display:flex; align-items:center; gap:8px; margin-bottom:12px;
               padding:8px 12px; background:var(--card); border:1px solid var(--border);
               border-radius:8px; }
    .avatar { width:28px; height:28px; border-radius:50%; background:var(--accent);
              color:#fff; font-size:13px; font-weight:700;
              display:flex; align-items:center; justify-content:center; flex-shrink:0; }
    .user-name { font-size:13px; font-weight:600; }
    .user-code { font-size:11px; color:var(--muted); margin-left:4px; }
    .conn-area { margin-left:auto; display:flex; align-items:center; gap:6px; }
    .dot { width:8px; height:8px; border-radius:50%; background:var(--warn); }
    .dot.live { background:var(--success); }
    .status-txt { font-size:11px; color:var(--muted); }
    .stat-row { display:flex; gap:10px; flex-wrap:wrap; margin-bottom:12px; }
    .stat-card { flex:1; min-width:110px; background:var(--card);
                 border:1px solid var(--border); border-radius:8px; padding:10px 14px; }
    .stat-card .label { font-size:10px; color:var(--muted); text-transform:uppercase; letter-spacing:.05em; }
    .stat-card .val { font-size:20px; font-weight:700; color:var(--accent); margin-top:2px; }
    .device-grid { display:grid; grid-template-columns:repeat(auto-fill,minmax(240px,1fr)); gap:10px; }
    .dev-card { background:var(--card); border:1px solid var(--border); border-radius:8px;
                padding:12px 14px; position:relative; }
    .dev-card .dev-name { font-size:14px; font-weight:600; margin-bottom:3px;
                          white-space:nowrap; overflow:hidden; text-overflow:ellipsis; padding-right:54px; }
    .dev-card .dev-id { font-size:11px; color:var(--muted); font-family:var(--mono); margin-bottom:10px; }
    .dev-card .dev-value { font-size:24px; font-weight:700; color:var(--accent); margin-bottom:4px; }
    .dev-card .dev-meta { font-size:11px; color:var(--muted); }
    .badge { display:inline-block; padding:2px 7px; border-radius:4px; font-size:10px;
             font-weight:700; position:absolute; top:10px; right:10px; }
    .badge.online  { background:#dcfce7; color:#15803d; }
    .badge.offline { background:#f1f5f9; color:#94a3b8; }
    .empty { text-align:center; padding:60px 0; color:var(--muted); font-size:14px; }
    .auth-err { display:none; text-align:center; padding:60px 0; color:var(--error); font-size:14px; }
  </style>
</head>
<body>
  <div class="userbar">
    <div class="avatar" id="av">{{ user_init }}</div>
    <span class="user-name">{{ user_name }}</span>
    <span class="user-code">{{ user_code }}</span>
    <div class="conn-area">
      <div class="dot" id="dot"></div>
      <span class="status-txt" id="status-txt">杩炴帴涓?..</span>
    </div>
  </div>
  <div class="stat-row">
    <div class="stat-card"><div class="label">璁惧鎬绘暟</div><div class="val" id="s-total">-</div></div>
    <div class="stat-card"><div class="label">鍦ㄧ嚎璁惧</div><div class="val" style="color:var(--success)" id="s-online">-</div></div>
    <div class="stat-card"><div class="label">鏈嶅姟鍣ㄦ椂闂?/div><div class="val" style="font-size:13px;color:var(--warn)" id="s-time">-</div></div>
  </div>
  <div class="device-grid" id="grid"></div>
  <div class="empty" id="empty" style="display:none">鏆傛棤璁惧鏁版嵁锛岃鍏堢偣鍑?鍚屾鏈湴璁惧鍒版湇鍔″櫒"</div>
  <div class="auth-err" id="auth-err">&#128274; 鐧诲綍宸插け鏁堬紝璇烽噸鏂扮櫥褰?/div>

  <script>
    const TOKEN = '{{ token }}';
    const dot = document.getElementById('dot');
    const statusTxt = document.getElementById('status-txt');

    function esc(v) {
      if (v == null) return '-';
      return String(v).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
    }
    function fmtTime(iso) {
      if (!iso) return '-';
      try {
        const d = new Date(iso);
        return d.toLocaleDateString('zh-CN',{month:'2-digit',day:'2-digit'}) + ' ' +
               d.toLocaleTimeString('zh-CN',{hour12:false});
      } catch(e) { return iso; }
    }

    function showAuthError() {
      document.getElementById('grid').style.display  = 'none';
      document.getElementById('empty').style.display = 'none';
      document.getElementById('auth-err').style.display = '';
      dot.classList.remove('live');
      statusTxt.textContent = '鏈繛鎺?;
    }

    function render(data) {
      const devices = data.devices || [];
      document.getElementById('s-total').textContent  = devices.length;
      document.getElementById('s-online').textContent = devices.filter(d => d.isOnline).length;
      document.getElementById('s-time').textContent   = fmtTime(data.serverTime);
      const grid = document.getElementById('grid');
      const empty = document.getElementById('empty');
      if (devices.length === 0) {
        grid.style.display  = 'none';
        empty.style.display = '';
        return;
      }
      grid.style.display  = '';
      empty.style.display = 'none';
      grid.innerHTML = devices.map(d => {
        const badge = d.isOnline
          ? '<span class="badge online">鍦ㄧ嚎</span>'
          : '<span class="badge offline">绂荤嚎</span>';
        const val = d.showValue
          ? `<div class="dev-value">${esc(d.showValue)}</div>`
          : `<div class="dev-value" style="color:var(--muted);font-size:16px;">鏆傛棤鏁版嵁</div>`;
        return `<div class="dev-card">${badge}
          <div class="dev-name">${esc(d.name)}</div>
          <div class="dev-id">${esc(d.businessDeviceId)}</div>
          ${val}
          <div class="dev-meta">鏈€鍚庢暟鎹細${fmtTime(d.lastDataTime)} &middot; 鍖呮暟锛?${esc(d.totalPackets)}</div>
        </div>`;
      }).join('');
    }

    // 淇敼鏃堕棿锛?026-05-29  淇敼鍘熷洜锛氬幓鎺?HEAD 棰勬璇锋眰锛岀洿鎺ュ缓绔?EventSource 杩炴帴
    //   HEAD 璇锋眰渚濊禆 @jwt_required 杩斿洖 401锛屼絾 EventSource 鏈韩鏃犳硶澶勭悊 HTTP 401锛?    //   鏀逛负鐩存帴杩炴帴锛岄€氳繃鏈嶅姟绔湪鏁版嵁涓祵鍏?auth_error 瀛楁閫氱煡璁よ瘉澶辫触
    function startSSE() {
      const es = new EventSource(`/api/dashboard/userstream?token=${encodeURIComponent(TOKEN)}`);
      es.onopen = () => {
        dot.classList.add('live');
        statusTxt.textContent = '瀹炴椂杩炴帴';
      };
      es.onmessage = e => {
        try {
          const msg = JSON.parse(e.data);
          if (msg.auth_error) { showAuthError(); es.close(); return; }
          render(msg);
        } catch(err) {}
      };
      es.onerror = () => {
        dot.classList.remove('live');
        statusTxt.textContent = '閲嶈繛涓?..';
      };
    }
    startSSE();
  </script>
</body>
</html>"""
    user_init = (user_name[0] if user_name else 'U').upper()
    return render_template_string(wpf_html, token=token,
                                  user_name=user_name, user_code=user_code,
                                  user_init=user_init)


# 修改时间：2026-06-01  修改原因：补充手机壳专用看板路由，供宿主应用以 WebView 内嵌访问
@dashboard_bp.route('/mobile', methods=['GET'])
def dashboard_mobile_page():
    token = request.args.get('token', '').strip()

    user_name = None
    user_code = None
    auth_error = None
    if not token:
        auth_error = 'not_logged_in'
    else:
        try:
            from utils import decode_jwt
            import jwt as _jwt
            payload = decode_jwt(token)
            user_name = payload.get('name') or payload.get('code') or 'User'
            user_code = payload.get('code') or ''
        except _jwt.ExpiredSignatureError:
            auth_error = 'token_expired'
            token = ''
        except Exception:
            auth_error = 'token_invalid'
            token = ''

    if auth_error:
        if auth_error == 'not_logged_in':
            msg = 'Please log in first'
            hint = 'Open the host application, sign in, then reload the dashboard.'
        elif auth_error == 'token_expired':
            msg = 'Login expired'
            hint = 'Refresh the session in the host application and reopen the dashboard.'
        else:
            msg = 'Invalid login state'
            hint = 'The host application token is invalid. Please sign in again.'
        error_html = (
            '<!DOCTYPE html>'
            '<html lang="en"><head><meta charset="utf-8"/>'
            '<meta name="viewport" content="width=device-width,initial-scale=1"/>'
            '<style>'
            'body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;'
            'font-family:"Segoe UI",Arial,sans-serif;background:#f8fafc;color:#334155;padding:24px;}'
            '.box{max-width:320px;text-align:center;background:#fff;border:1px solid #e2e8f0;'
            'border-radius:18px;padding:28px 22px;box-shadow:0 18px 36px rgba(15,23,42,.08);}'
            '.icon{font-size:36px;margin-bottom:12px;}.msg{font-size:18px;font-weight:700;color:#0f172a;}'
            '.hint{font-size:13px;line-height:1.6;color:#64748b;margin-top:10px;}'
            '</style></head>'
            '<body><div class="box">'
            '<div class="icon">&#128241;</div>'
            f'<div class="msg">{msg}</div>'
            f'<div class="hint">{hint}</div>'
            '</div></body></html>'
        )
        return error_html, 200, {'Content-Type': 'text/html; charset=utf-8'}

    mobile_html = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"/>
  <title>Cloud Dashboard</title>
  <style>
    :root {
      --bg: #f5f7fb; --card: #ffffff; --border: #dbe3ef;
      --accent: #0f766e; --text: #0f172a; --muted: #64748b;
      --ok: #16a34a; --offline: #94a3b8;
    }
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; background: linear-gradient(180deg, #ecfeff 0%, var(--bg) 28%, var(--bg) 100%); color: var(--text); }
    body { font-family: 'Segoe UI', Arial, sans-serif; min-height: 100vh; }
    .shell { width: 100vw; max-width: 100vw; padding: 16px 14px 24px; }
    .hero { background: linear-gradient(135deg, #134e4a 0%, #0f766e 100%); color: #fff; border-radius: 22px; padding: 18px 16px; box-shadow: 0 18px 40px rgba(15, 118, 110, .22); }
    .hero-top { display: flex; align-items: center; gap: 12px; }
    .avatar { width: 44px; height: 44px; border-radius: 14px; background: rgba(255,255,255,.18); display: flex; align-items: center; justify-content: center; font-size: 18px; font-weight: 700; }
    .hero h1 { margin: 0; font-size: 18px; line-height: 1.2; }
    .hero p { margin: 3px 0 0; font-size: 13px; color: rgba(255,255,255,.8); }
    .conn { margin-left: auto; display: flex; align-items: center; gap: 6px; font-size: 12px; color: rgba(255,255,255,.86); }
    .dot { width: 9px; height: 9px; border-radius: 50%; background: #fbbf24; }
    .dot.live { background: #86efac; }
    .stats { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 10px; margin-top: 14px; }
    .stat { background: rgba(255,255,255,.14); border: 1px solid rgba(255,255,255,.12); border-radius: 16px; padding: 12px; min-height: 44px; }
    .stat-label { font-size: 11px; color: rgba(255,255,255,.72); text-transform: uppercase; letter-spacing: .05em; }
    .stat-value { margin-top: 4px; font-size: 20px; font-weight: 700; }
    .list { margin-top: 14px; display: grid; gap: 10px; }
    .card { background: var(--card); border: 1px solid var(--border); border-radius: 18px; padding: 14px; box-shadow: 0 8px 24px rgba(15,23,42,.05); }
    .card-top { display: flex; align-items: flex-start; gap: 10px; }
    .name { font-size: 15px; font-weight: 700; line-height: 1.35; }
    .bid { margin-top: 4px; font-size: 11px; color: var(--muted); word-break: break-all; }
    .badge { margin-left: auto; min-height: 44px; padding: 0 12px; border-radius: 14px; display: inline-flex; align-items: center; justify-content: center; font-size: 12px; font-weight: 700; }
    .badge.online { background: #dcfce7; color: var(--ok); }
    .badge.offline { background: #f1f5f9; color: var(--offline); }
    .value { margin-top: 12px; font-size: 28px; font-weight: 800; color: var(--accent); letter-spacing: -.02em; }
    .value.empty { font-size: 15px; font-weight: 600; color: var(--muted); }
    .meta { margin-top: 10px; font-size: 12px; line-height: 1.6; color: var(--muted); }
    .empty, .auth-err { display: none; margin-top: 14px; background: var(--card); border: 1px dashed var(--border); border-radius: 18px; padding: 26px 18px; text-align: center; }
    .auth-err { color: #b91c1c; }
    @media (max-width: 380px) {
      .shell { padding: 12px 10px 20px; }
      .hero { padding: 16px 14px; border-radius: 18px; }
      .stats { grid-template-columns: 1fr; }
      .value { font-size: 24px; }
    }
  </style>
</head>
<body>
  <main class="shell">
    <section class="hero">
      <div class="hero-top">
        <div class="avatar">{{ user_init }}</div>
        <div>
          <h1>{{ user_name }}</h1>
          <p>{{ user_code }}</p>
        </div>
        <div class="conn">
          <span class="dot" id="dot"></span>
          <span id="status-txt">Connecting</span>
        </div>
      </div>
      <div class="stats">
        <div class="stat"><div class="stat-label">Devices</div><div class="stat-value" id="s-total">-</div></div>
        <div class="stat"><div class="stat-label">Online</div><div class="stat-value" id="s-online">-</div></div>
        <div class="stat" style="grid-column: 1 / -1;"><div class="stat-label">Server Time</div><div class="stat-value" style="font-size:14px;" id="s-time">-</div></div>
      </div>
    </section>
    <section class="list" id="list"></section>
    <section class="empty" id="empty">No device data yet. Sync a device first, then reopen this dashboard.</section>
    <section class="auth-err" id="auth-err">Login expired. Return to the host app and sign in again.</section>
  </main>
  <script>
    const TOKEN = '{{ token }}';
    const dot = document.getElementById('dot');
    const statusTxt = document.getElementById('status-txt');

    function esc(v) {
      if (v == null) return '-';
      return String(v).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
    }
    function fmtTime(iso) {
      if (!iso) return '-';
      try {
        const d = new Date(iso);
        return d.toLocaleDateString('zh-CN', {month:'2-digit', day:'2-digit'}) + ' ' + d.toLocaleTimeString('zh-CN', {hour12:false});
      } catch (e) {
        return iso;
      }
    }
    function showAuthError() {
      document.getElementById('list').style.display = 'none';
      document.getElementById('empty').style.display = 'none';
      document.getElementById('auth-err').style.display = 'block';
      dot.classList.remove('live');
      statusTxt.textContent = 'Disconnected';
    }
    function render(data) {
      const devices = data.devices || [];
      document.getElementById('s-total').textContent = devices.length;
      document.getElementById('s-online').textContent = devices.filter(d => d.isOnline).length;
      document.getElementById('s-time').textContent = fmtTime(data.serverTime);
      const list = document.getElementById('list');
      const empty = document.getElementById('empty');
      if (!devices.length) {
        list.innerHTML = '';
        empty.style.display = 'block';
        return;
      }
      empty.style.display = 'none';
      list.style.display = 'grid';
      list.innerHTML = devices.map(d => {
        const badgeClass = d.isOnline ? 'online' : 'offline';
        const badgeText = d.isOnline ? 'Online' : 'Offline';
        const valueHtml = d.showValue
          ? `<div class="value">${esc(d.showValue)}</div>`
          : '<div class="value empty">No measurements yet</div>';
        return `<article class="card"><div class="card-top"><div><div class="name">${esc(d.name)}</div><div class="bid">${esc(d.businessDeviceId)}</div></div><div class="badge ${badgeClass}">${badgeText}</div></div>${valueHtml}<div class="meta">Last data: ${fmtTime(d.lastDataTime)}<br/>Packets: ${esc(d.totalPackets)}</div></article>`;
      }).join('');
    }

    const es = new EventSource(`/api/dashboard/userstream?token=${encodeURIComponent(TOKEN)}`);
    es.onopen = () => {
      dot.classList.add('live');
      statusTxt.textContent = 'Live';
    };
    es.onmessage = e => {
      try {
        const msg = JSON.parse(e.data);
        if (msg.auth_error) {
          showAuthError();
          es.close();
          return;
        }
        render(msg);
      } catch (err) {}
    };
    es.onerror = () => {
      dot.classList.remove('live');
      statusTxt.textContent = 'Reconnecting';
    };

    // 修改时间：2026-06-01  修改原因：宿主内嵌 WebView 禁止外跳浏览器，所有链接在当前容器内打开
    document.addEventListener('click', function(evt) {
      const anchor = evt.target.closest('a[href]');
      if (!anchor) return;
      const href = anchor.getAttribute('href') || '';
      if (!href || href.startsWith('#')) return;
      evt.preventDefault();
      window.location.assign(anchor.href);
    }, true);
    window.open = function(url) {
      if (!url) return null;
      window.location.assign(url);
      return null;
    };
  </script>
</body>
</html>"""
    user_init = (user_name[0] if user_name else 'U').upper()
    return render_template_string(
        mobile_html,
        token=token,
        user_name=user_name,
        user_code=user_code,
        user_init=user_init,
    )


# 淇敼鏃堕棿锛?026-05-29  淇敼鍘熷洜锛氱敤 app.app_context() 鏇挎崲 stream_with_context锛?#   閬垮厤 Flask 3.x 涓姹備笂涓嬫枃鍦ㄨ鍥惧嚱鏁拌繑鍥炲悗琚攢姣佸鑷?SSE 鐢熸垚鍣ㄦ棤娉曡闂暟鎹簱鐨勯棶棰?@dashboard_bp.route('/userstream', methods=['GET'])
def _build_user_stream_payload(user_id: int):
    bindings = DeviceBinding.query.filter_by(user_id=user_id, is_deleted=False).all()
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
        latest_measurement = (
            MeasurementData.query
            .filter_by(device_id=device.id, is_deleted=False)
            .order_by(MeasurementData.measured_at.desc())
            .first()
        )
        show_value = None
        last_data_time = stream_meta.last_data_time if stream_meta else None
        if last_data_time and last_data_time.tzinfo is None:
            last_data_time = last_data_time.replace(tzinfo=timezone.utc)
        relay_time = latest_record.recv_time if latest_record else None
        measurement_time = latest_measurement.measured_at if latest_measurement else None
        if relay_time and relay_time.tzinfo is None:
            relay_time = relay_time.replace(tzinfo=timezone.utc)
        if measurement_time and measurement_time.tzinfo is None:
            measurement_time = measurement_time.replace(tzinfo=timezone.utc)

        if latest_measurement:
            show_value = latest_measurement.show_value or str(latest_measurement.value)
            if not last_data_time or (measurement_time and measurement_time > last_data_time):
                last_data_time = measurement_time

        if latest_record:
            if not last_data_time:
                last_data_time = relay_time
            elif relay_time and relay_time > last_data_time:
                last_data_time = relay_time
            if latest_record.parse_ok and latest_record.payload_hex and (
                not measurement_time or (relay_time and relay_time >= measurement_time)
            ):
                try:
                    m, _ = parse_measurement(latest_record.payload_hex)
                    if m:
                        show_value = m.show_value
                except Exception:
                    pass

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
    return {
        'devices': devices,
        'serverTime': now.isoformat(),
        'userId': user_id,
    }


@dashboard_bp.route('/userstream', methods=['GET'])
@jwt_required
def user_stream():
    user_id = g.jwt_user_id
    app = current_app._get_current_object()

    def event_stream():
        with app.app_context():
            # 修改时间：2026-06-01  修改原因：改为按用户事件驱动推送，替代固定间隔全量轮询
            last_revision = get_user_revision(user_id)
            try:
                first_data = _build_user_stream_payload(user_id)
                yield f"data: {json.dumps(first_data, ensure_ascii=False)}\n\n"
            except Exception:
                yield ": retry\n\n"
            while True:
                try:
                    new_revision = wait_for_user_update(user_id, last_revision, timeout_sec=25.0)
                    if new_revision == last_revision:
                        yield ": ping\n\n"
                        continue
                    last_revision = new_revision
                    data = _build_user_stream_payload(user_id)
                    yield f"data: {json.dumps(data, ensure_ascii=False)}\n\n"
                except Exception:
                    # 鍑洪敊鏃跺彂閫佸績璺充繚鎸佽繛鎺ワ紝涓嬫寰幆閲嶈瘯
                    yield ": retry\n\n"

    return Response(
        event_stream(),
        mimetype='text/event-stream',
        headers={
            'Cache-Control': 'no-cache',
            'X-Accel-Buffering': 'no',
            'Connection': 'keep-alive',
        },
    )
