from flask import Blueprint, jsonify, g, request, render_template_string
from models.device import DeviceBinding, DeviceStreamMeta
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
    # lightweight placeholder board for webview-first strategy
    title = request.args.get('title', 'MeterHelper Dashboard')
    html = """
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>{{ title }}</title>
  <style>
    body { font-family: Arial, sans-serif; margin: 24px; background: #f5f6fa; }
    .card { background: #fff; border-radius: 12px; padding: 16px; box-shadow: 0 2px 6px rgba(0,0,0,0.08); }
    .hint { color: #666; margin-top: 8px; }
  </style>
</head>
<body>
  <div class="card">
    <h2>{{ title }}</h2>
    <p>Dashboard module is ready.</p>
    <p class="hint">Next step: connect realtime websocket/SSE stream and chart rendering.</p>
  </div>
</body>
</html>
"""
    return render_template_string(html, title=title)

