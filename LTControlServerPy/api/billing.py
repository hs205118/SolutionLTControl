import uuid
from datetime import datetime, timezone
from datetime import timedelta
from decimal import Decimal, ROUND_HALF_UP
from flask import Blueprint, request, jsonify, g, current_app
from extensions import db
from models.device import BillingOrder
from models.membership import ActivationCardCategory, PaymentAccount
from billing.service import BillingService, BillingError, CallbackResult
from models.log import PaymentNotifyEvent, PaymentNotifyIpBlock
from utils import jwt_required

billing_bp = Blueprint('billing', __name__)
PAYMENT_ACTIVATION_DISABLED_MESSAGE = '微信/支付宝激活已停用，请使用卡密激活'


def _new_order_no() -> str:
    return f"ORD{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}{uuid.uuid4().hex[:8].upper()}"


def _source_ip() -> str:
    forwarded = (request.headers.get('X-Forwarded-For') or '').strip()
    if forwarded:
        return forwarded.split(',')[0].strip()
    return (request.remote_addr or '').strip() or 'unknown'


def _is_notify_event_processed(event_id: str) -> bool:
    if not event_id:
        return False
    existing = PaymentNotifyEvent.query.filter_by(event_id=event_id, is_deleted=False).first()
    return bool(existing and existing.success)


def _is_ip_blocked(channel: str, ip: str) -> bool:
    now = datetime.now(timezone.utc)
    blocked = PaymentNotifyIpBlock.query.filter_by(channel=channel, ip=ip, is_deleted=False).first()
    if not blocked:
        return False
    block_until = blocked.block_until
    if block_until.tzinfo is None:
        block_until = block_until.replace(tzinfo=timezone.utc)
    if block_until <= now:
        blocked.is_deleted = True
        blocked.update_date_time = now
        db.session.commit()
        return False
    return True


def _record_notify_failure_and_maybe_block(channel: str, ip: str, message: str):
    window_seconds = int(current_app.config.get('PAYMENT_NOTIFY_FAIL_WINDOW_SECONDS', 300))
    threshold = int(current_app.config.get('PAYMENT_NOTIFY_FAIL_BLOCK_THRESHOLD', 10))
    block_seconds = int(current_app.config.get('PAYMENT_NOTIFY_BLOCK_SECONDS', 900))
    now = datetime.now(timezone.utc)
    window_start = now.timestamp() - window_seconds

    fail_count = PaymentNotifyEvent.query.filter(
        PaymentNotifyEvent.channel == channel,
        PaymentNotifyEvent.source_ip == ip,
        PaymentNotifyEvent.success.is_(False),
        PaymentNotifyEvent.create_date_time >= datetime.fromtimestamp(window_start, timezone.utc),
        PaymentNotifyEvent.is_deleted.is_(False),
    ).count()

    if fail_count >= threshold:
        block_until = now + timedelta(seconds=block_seconds)
        obj = PaymentNotifyIpBlock.query.filter_by(channel=channel, ip=ip, is_deleted=False).first()
        if not obj:
            obj = PaymentNotifyIpBlock(channel=channel, ip=ip, block_until=block_until)
            db.session.add(obj)
        obj.block_until = block_until
        obj.fail_count_window = fail_count
        obj.reason = message[:255] if message else 'notify failure threshold reached'
        obj.update_date_time = now
        current_app.logger.error(
            f'[PAYMENT-SECURITY] callback IP blocked: channel={channel}, ip={ip}, fail_count={fail_count}, block_until={block_until.isoformat()}'
        )
    else:
        current_app.logger.warning(
            f'[PAYMENT-SECURITY] callback failure: channel={channel}, ip={ip}, fail_count={fail_count}, reason={message}'
        )


def _record_notify_event(channel: str, event_id: str, order_no: str, external_trade_no: str, success: bool, message: str):
    if not event_id:
        return
    existing = PaymentNotifyEvent.query.filter_by(event_id=event_id, is_deleted=False).first()
    if existing:
        existing.channel = channel
        existing.order_no = order_no
        existing.external_trade_no = external_trade_no
        existing.source_ip = _source_ip()
        existing.success = success
        existing.message = message
        existing.update_date_time = datetime.now(timezone.utc)
        return
    db.session.add(PaymentNotifyEvent(
        channel=channel,
        event_id=event_id,
        order_no=order_no,
        external_trade_no=external_trade_no,
        source_ip=_source_ip(),
        success=success,
        message=message,
    ))


@billing_bp.route('/createOrder', methods=['POST'])
@jwt_required
def create_order():
    return jsonify(Success=False, Message=PAYMENT_ACTIVATION_DISABLED_MESSAGE), 410
    data = request.get_json(silent=True) or {}
    channel = (data.get('Channel') or '').strip().lower()
    if channel not in ('wechat', 'alipay'):
        return jsonify(Success=False, Message='Channel must be wechat or alipay'), 400

    # 修改时间：2026-05-31  修改原因：按会员套餐创建官方订单，不再接受手工金额+收款码模式
    category_id = data.get('CategoryId') or data.get('PlanId')
    try:
        category_id = int(category_id)
    except (TypeError, ValueError):
        return jsonify(Success=False, Message='CategoryId is required'), 400

    category = ActivationCardCategory.query.filter_by(
        id=category_id,
        is_active=True,
        is_deleted=False,
    ).first()
    if not category:
        return jsonify(Success=False, Message='Membership category not found'), 404

    account = PaymentAccount.query.filter_by(
        channel=channel,
        is_active=True,
        is_deleted=False,
    ).order_by(PaymentAccount.id.desc()).first()
    if not account:
        return jsonify(Success=False, Message='No active payment account configured for this channel'), 400
    if not account.is_merchant_ready:
        return jsonify(
            Success=False,
            Message=f'Payment account is not ready: {", ".join(account.missing_required_fields)}',
        ), 400

    amount_cent = int((Decimal(str(category.price_yuan or 0)) * Decimal('100')).quantize(Decimal('1'), rounding=ROUND_HALF_UP))
    if amount_cent <= 0:
        return jsonify(Success=False, Message='Membership category price must be > 0'), 400

    subject = (data.get('Subject') or '').strip() or f'MeterHelper {category.name}'
    expire_minutes = int(current_app.config.get('ORDER_EXPIRE_MINUTES', 15))
    order_expire_at = datetime.now(timezone.utc) + timedelta(minutes=max(1, expire_minutes))
    order = BillingOrder(
        user_id=g.jwt_user_id,
        order_no=_new_order_no(),
        channel=channel,
        payment_account_id=account.id,
        plan_category_id=category.id,
        duration_days_snapshot=int(category.duration_days or 0),
        subject=subject,
        amount_cent=amount_cent,
        status='created',
        order_expire_at=order_expire_at,
    )
    db.session.add(order)
    db.session.flush()

    try:
        provider = BillingService.create_provider_order(order, account)
    except BillingError as exc:
        db.session.rollback()
        return jsonify(Success=False, Message=exc.message), exc.status_code

    db.session.commit()
    return jsonify(
        Success=True,
        Message='order created',
        Data={
            'OrderNo': order.order_no,
            'Channel': order.channel,
            'CategoryId': category.id,
            'AmountCent': order.amount_cent,
            'Status': order.status,
            'OrderExpireAt': order.order_expire_at.strftime('%Y-%m-%dT%H:%M:%SZ') if order.order_expire_at else None,
            'PayData': provider.provider_payload,
        },
    )


@billing_bp.route('/orderStatus', methods=['GET'])
@jwt_required
def order_status():
    """GET /api/billing/orderStatus?OrderNo=... — 当前用户订单状态查询"""
    # 修改时间：2026-05-31  修改原因：普通用户扫码支付后需轮询订单状态确认是否已激活
    order_no = (request.args.get('OrderNo') or '').strip()
    if not order_no:
        return jsonify(Success=False, Message='OrderNo required'), 400

    order = BillingOrder.query.filter_by(order_no=order_no, is_deleted=False).first()
    if not order:
        return jsonify(Success=False, Message='Order not found'), 404
    if order.user_id != g.jwt_user_id:
        return jsonify(Success=False, Message='Order owner mismatch'), 403

    return jsonify(Success=True, Data={
        'OrderNo': order.order_no,
        'Channel': order.channel,
        'Status': order.status,
        'AmountCent': int(order.amount_cent or 0),
        'PaidAmountCent': int(order.paid_amount_cent or 0) if order.paid_amount_cent is not None else None,
        'OrderExpireAt': order.order_expire_at.strftime('%Y-%m-%dT%H:%M:%SZ') if order.order_expire_at else None,
        'PaidAt': order.paid_at.strftime('%Y-%m-%dT%H:%M:%SZ') if order.paid_at else None,
        'ExternalTradeNo': order.external_trade_no,
        'PlanCategoryId': order.plan_category_id,
        'DurationDays': order.duration_days_snapshot,
    })


@billing_bp.route('/mockPaid', methods=['POST'])
@jwt_required
def mock_paid():
    return jsonify(Success=False, Message=PAYMENT_ACTIVATION_DISABLED_MESSAGE), 410
    # 修改时间：2026-05-31  修改原因：生产环境禁用 mockPaid，避免测试接口被滥用绕过真实支付
    allow_mock = bool(current_app.config.get('BILLING_ENABLE_MOCK_PAID', False)) or bool(current_app.config.get('TESTING', False))
    if not allow_mock:
        return jsonify(Success=False, Message='mockPaid is disabled'), 403

    data = request.get_json(silent=True) or {}
    order_no = (data.get('OrderNo') or '').strip()
    if not order_no:
        return jsonify(Success=False, Message='OrderNo required')
    order = BillingOrder.query.filter_by(order_no=order_no, is_deleted=False).first()
    if not order:
        return jsonify(Success=False, Message='Order not found')
    if order.user_id != g.jwt_user_id:
        return jsonify(Success=False, Message='Order owner mismatch')

    try:
        BillingService.complete_order_paid(
            order,
            callback=CallbackResult(
                order_no=order.order_no,
                external_trade_no=data.get('ExternalTradeNo') or f'MOCK-{uuid.uuid4().hex[:16]}',
                paid_amount_cent=int(order.amount_cent or 0),
                raw_payload={'mock': True, 'order_no': order.order_no},
            ),
        )
    except BillingError as exc:
        db.session.rollback()
        return jsonify(Success=False, Message=exc.message), exc.status_code
    return jsonify(Success=True, Message='order paid')


@billing_bp.route('/wechat/notify', methods=['POST'])
def wechat_notify():
    return jsonify(code='FAIL', message=PAYMENT_ACTIVATION_DISABLED_MESSAGE), 410
    raw_body = request.get_data(as_text=True) or ''
    event_id = ''
    source_ip = _source_ip()
    if _is_ip_blocked('wechat', source_ip):
        return jsonify(code='FAIL', message='source ip temporarily blocked'), 403
    try:
        body = request.get_json(silent=True) or {}
        event_id = (body.get('id') or '').strip()
        if not event_id:
            raise BillingError('wechat notify event id missing', 400)
        if _is_notify_event_processed(event_id):
            return jsonify(code='SUCCESS', message='duplicate ignored')

        accounts = PaymentAccount.query.filter_by(
            channel='wechat',
            is_active=True,
            is_deleted=False,
        ).order_by(PaymentAccount.id.desc()).all()
        if not accounts:
            raise BillingError('wechat payment account not configured', 400)

        callback = None
        matched_account = None
        for account in accounts:
            try:
                callback = BillingService.verify_wechat_callback(account, raw_body, dict(request.headers))
                matched_account = account
                break
            except BillingError:
                continue
        if not callback:
            raise BillingError('wechat callback verify/decrypt failed for all active accounts', 400)
        if not callback.order_no:
            raise BillingError('out_trade_no missing', 400)

        order = BillingOrder.query.filter_by(order_no=callback.order_no, is_deleted=False).first()
        if not order:
            raise BillingError('order not found', 404)
        if order.channel != 'wechat':
            raise BillingError('order channel mismatch', 400)
        if not matched_account:
            raise BillingError('wechat account not matched', 400)

        BillingService.complete_order_paid(order, callback, expected_payment_account=matched_account)
        _record_notify_event(
            channel='wechat',
            event_id=event_id,
            order_no=order.order_no,
            external_trade_no=callback.external_trade_no,
            success=True,
            message='ok',
        )
        db.session.commit()
        return jsonify(code='SUCCESS', message='成功')
    except BillingError as exc:
        db.session.rollback()
        _record_notify_event(
            channel='wechat',
            event_id=event_id,
            order_no='',
            external_trade_no='',
            success=False,
            message=exc.message,
        )
        _record_notify_failure_and_maybe_block('wechat', source_ip, exc.message)
        db.session.commit()
        return jsonify(code='FAIL', message=exc.message), exc.status_code
    except Exception as exc:
        db.session.rollback()
        _record_notify_event(
            channel='wechat',
            event_id=event_id,
            order_no='',
            external_trade_no='',
            success=False,
            message='unexpected',
        )
        _record_notify_failure_and_maybe_block('wechat', source_ip, str(exc))
        db.session.commit()
        return jsonify(code='FAIL', message='unexpected error'), 500


@billing_bp.route('/alipay/notify', methods=['POST'])
def alipay_notify():
    return PAYMENT_ACTIVATION_DISABLED_MESSAGE, 410
    form_data = request.form.to_dict(flat=True)
    source_ip = _source_ip()
    if _is_ip_blocked('alipay', source_ip):
        return 'source ip temporarily blocked', 403

    event_id = (form_data.get('notify_id') or '').strip()
    if not event_id:
        return 'notify_id missing', 400
    if _is_notify_event_processed(event_id):
        return 'success'

    out_trade_no = (form_data.get('out_trade_no') or '').strip()
    try:
        if not out_trade_no:
            raise BillingError('out_trade_no missing', 400)

        order = BillingOrder.query.filter_by(order_no=out_trade_no, is_deleted=False).first()
        if not order:
            raise BillingError('order not found', 404)
        if order.channel != 'alipay':
            raise BillingError('order channel mismatch', 400)

        account = PaymentAccount.query.filter_by(
            id=order.payment_account_id,
            channel='alipay',
            is_active=True,
            is_deleted=False,
        ).first()
        if not account:
            raise BillingError('alipay payment account not found', 400)

        callback = BillingService.verify_alipay_callback(account, form_data)
        BillingService.complete_order_paid(order, callback, expected_payment_account=account)
        _record_notify_event(
            channel='alipay',
            event_id=event_id,
            order_no=order.order_no,
            external_trade_no=callback.external_trade_no,
            success=True,
            message='ok',
        )
        db.session.commit()
        return 'success'
    except BillingError as exc:
        db.session.rollback()
        _record_notify_event(
            channel='alipay',
            event_id=event_id,
            order_no=out_trade_no,
            external_trade_no=(form_data.get('trade_no') or '').strip(),
            success=False,
            message=exc.message,
        )
        _record_notify_failure_and_maybe_block('alipay', source_ip, exc.message)
        db.session.commit()
        return exc.message, exc.status_code
    except Exception as exc:
        db.session.rollback()
        _record_notify_event(
            channel='alipay',
            event_id=event_id,
            order_no=out_trade_no,
            external_trade_no=(form_data.get('trade_no') or '').strip(),
            success=False,
            message='unexpected',
        )
        _record_notify_failure_and_maybe_block('alipay', source_ip, str(exc))
        db.session.commit()
        return 'unexpected error', 500
