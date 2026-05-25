import uuid
from datetime import datetime, timezone
from flask import Blueprint, request, jsonify, g
from extensions import db
from models.device import BillingOrder
from utils import jwt_required

billing_bp = Blueprint('billing', __name__)


def _new_order_no() -> str:
    return f"ORD{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}{uuid.uuid4().hex[:8].upper()}"


@billing_bp.route('/createOrder', methods=['POST'])
@jwt_required
def create_order():
    data = request.get_json(silent=True) or {}
    channel = (data.get('Channel') or '').strip().lower()
    if channel not in ('wechat', 'alipay'):
        return jsonify(Success=False, Message='Channel must be wechat or alipay')

    amount_cent = int(data.get('AmountCent') or 0)
    subject = (data.get('Subject') or '').strip() or 'MeterHelper service'
    order = BillingOrder(
        user_id=g.jwt_user_id,
        order_no=_new_order_no(),
        channel=channel,
        subject=subject,
        amount_cent=amount_cent,
        status='created',
    )
    db.session.add(order)
    db.session.commit()
    return jsonify(
        Success=True,
        Message='order created',
        Data={
            'OrderNo': order.order_no,
            'Channel': order.channel,
            'AmountCent': order.amount_cent,
            'Status': order.status,
        },
    )


@billing_bp.route('/mockPaid', methods=['POST'])
@jwt_required
def mock_paid():
    data = request.get_json(silent=True) or {}
    order_no = (data.get('OrderNo') or '').strip()
    if not order_no:
        return jsonify(Success=False, Message='OrderNo required')
    order = BillingOrder.query.filter_by(order_no=order_no, is_deleted=False).first()
    if not order:
        return jsonify(Success=False, Message='Order not found')
    if order.user_id != g.jwt_user_id:
        return jsonify(Success=False, Message='Order owner mismatch')

    order.status = 'paid'
    order.paid_at = datetime.now(timezone.utc)
    order.external_trade_no = data.get('ExternalTradeNo') or f'MOCK-{uuid.uuid4().hex[:16]}'
    db.session.commit()
    return jsonify(Success=True, Message='order paid')

