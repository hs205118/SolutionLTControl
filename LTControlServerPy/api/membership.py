# 修改时间：2026-05-30  修改原因：新增用户侧会员接口（查看状态、激活卡激活、查询套餐）
# 修改时间：2026-06-01  修改原因：明确 membership 为主路激活接口，新代码统一走 /api/membership/activateCard
import re
from datetime import datetime, timedelta, timezone
from flask import Blueprint, jsonify, request, g
from flask import current_app
from extensions import db
from utils import jwt_required
from models.membership import (
    ActivationCard, ActivationCardUsage, MembershipRecord,
    UserMembership, PaymentAccount, ActivationCardCategory,
)
from models.log import CardActivationAttempt

membership_bp = Blueprint('membership', __name__)

_CARD_CODE_PATTERN = re.compile(r'^[A-Z0-9\-]{12,80}$')


def _client_ip() -> str:
    forwarded = (request.headers.get('X-Forwarded-For') or '').strip()
    if forwarded:
        return forwarded.split(',')[0].strip()
    return (request.remote_addr or '').strip() or 'unknown'


def _record_card_attempt(user_id: int, ip: str, card_code: str, success: bool, reason: str):
    prefix = ActivationCard.hash_code(card_code)[:16] if card_code else None
    db.session.add(CardActivationAttempt(
        user_id=user_id,
        ip=ip,
        card_hash_prefix=prefix,
        success=success,
        reason=reason,
    ))


def _too_many_failed_attempts(user_id: int, ip: str) -> bool:
    window_seconds = int(current_app.config.get('CARD_ACTIVATE_FAIL_WINDOW_SECONDS', 600))
    fail_limit = int(current_app.config.get('CARD_ACTIVATE_FAIL_LIMIT', 15))
    window_start = datetime.now(timezone.utc) - timedelta(seconds=window_seconds)
    user_fail_count = CardActivationAttempt.query.filter(
        CardActivationAttempt.success.is_(False),
        CardActivationAttempt.create_date_time >= window_start,
        CardActivationAttempt.user_id == user_id,
    ).count()
    # IP 阈值放宽，避免共享出口 IP 导致误伤其他账号。
    ip_fail_count = CardActivationAttempt.query.filter(
        CardActivationAttempt.success.is_(False),
        CardActivationAttempt.create_date_time >= window_start,
        CardActivationAttempt.ip == ip,
        CardActivationAttempt.user_id.is_(None),
    ).count()
    return user_fail_count >= fail_limit or ip_fail_count >= fail_limit * 5


# ─── 共用辅助 ────────────────────────────────────────────────────────────────

def _extend_membership(user_id: int, duration_days: int, activation_type: str,
                       ref_card_id=None, ref_order_id=None, operator_id=None, note=None):
    """
    延长用户会员到期时间，并写入激活记录。
    若会员尚在有效期内则从当前到期时间续延，否则从现在起计算。
    返回 (UserMembership, MembershipRecord)。
    """
    now = datetime.now(timezone.utc)

    membership = UserMembership.query.filter_by(user_id=user_id, is_deleted=False).first()
    if not membership:
        membership = UserMembership(user_id=user_id)
        db.session.add(membership)

    # 确定续费起点
    current_expire = membership.expire_at
    if current_expire and current_expire.tzinfo is None:
        current_expire = current_expire.replace(tzinfo=timezone.utc)

    if current_expire and current_expire > now:
        start_date = current_expire          # 叠加在有效期末尾
    else:
        start_date = now                     # 已过期或从未激活，从现在开始

    new_expire = start_date + timedelta(days=duration_days)
    membership.expire_at = new_expire

    record = MembershipRecord(
        user_id=user_id,
        activation_type=activation_type,
        duration_days=duration_days,
        start_date=start_date,
        end_date=new_expire,
        ref_card_id=ref_card_id,
        ref_order_id=ref_order_id,
        operator_id=operator_id,
        note=note,
    )
    db.session.add(record)
    db.session.flush()
    return membership, record


def _consume_card_for_user_membership(card: ActivationCard, user_id: int):
    existing = ActivationCardUsage.query.filter_by(
        card_id=card.id,
        user_id=user_id,
        device_id=None,
        is_deleted=False,
    ).first()
    if existing:
        return None, None, 'used_by_user'

    used_count = ActivationCardUsage.query.filter_by(card_id=card.id, is_deleted=False).count()
    limit = card.activation_limit_effective
    if used_count >= limit:
        card.is_used = True
        return None, None, 'used'

    duration_days = card.duration_days_effective
    if duration_days <= 0:
        return None, None, 'duration'

    membership, record = _extend_membership(
        user_id=user_id,
        duration_days=duration_days,
        activation_type='card',
        ref_card_id=card.id,
        note=f'Activation card type: {card.card_name_snapshot or (card.category.name if card.category else "N/A")}',
    )
    now = datetime.now(timezone.utc)
    db.session.add(ActivationCardUsage(
        card_id=card.id,
        user_id=user_id,
        device_id=None,
        membership_record_id=record.id,
        activated_at=now,
        expire_before=record.start_date,
        expire_after=record.end_date,
        note='User membership activation',
    ))
    card.is_used = (used_count + 1) >= limit
    card.used_by_user_id = user_id
    card.used_at = now
    card.update_date_time = now
    return membership, record, None


def _calc_remaining_days(base_time: datetime, expire_at: datetime) -> float:
    if not expire_at:
        return 0.0
    exp = expire_at
    if exp.tzinfo is None:
        exp = exp.replace(tzinfo=timezone.utc)
    bt = base_time
    if bt.tzinfo is None:
        bt = bt.replace(tzinfo=timezone.utc)
    delta = (exp - bt).total_seconds() / 86400.0
    return round(max(0.0, delta), 2)


# ─── API：查询会员状态 ────────────────────────────────────────────────────────

@membership_bp.route('/status', methods=['GET'])
@jwt_required
def get_status():
    """GET /api/membership/status — 返回当前用户会员状态"""
    user_id = g.jwt_user_id
    membership = UserMembership.query.filter_by(user_id=user_id, is_deleted=False).first()
    if not membership or not membership.expire_at:
        return jsonify(Success=True, Data={
            'IsActive': False,
            'EverActivated': False,
            'ExpireAt': None,
        })

    expire_at = membership.expire_at
    if expire_at.tzinfo is None:
        expire_at = expire_at.replace(tzinfo=timezone.utc)

    return jsonify(Success=True, Data={
        'IsActive': membership.is_active,
        'EverActivated': True,
        'ExpireAt': expire_at.strftime('%Y-%m-%dT%H:%M:%SZ'),
    })


# ─── API：激活卡激活 ──────────────────────────────────────────────────────────

@membership_bp.route('/activateCard', methods=['POST'])
@jwt_required
def activate_card():
    """
    POST /api/membership/activateCard
    Body: { "CardCode": "LTMC-XXXX-XXXX" }
    用户提交激活卡明文，服务器计算 SHA-256 校验并完成激活。
    """
    body = request.get_json(silent=True) or {}
    card_code = (body.get('CardCode') or '').strip().upper()
    user_id = g.jwt_user_id
    ip = _client_ip()

    # 修改时间：2026-05-31  修改原因：防止卡密暴力尝试，按用户/IP窗口限流
    if _too_many_failed_attempts(user_id=user_id, ip=ip):
        return jsonify(Success=False, Message='Too many attempts, please try again later'), 429

    if not card_code:
        _record_card_attempt(user_id=user_id, ip=ip, card_code='', success=False, reason='empty')
        db.session.commit()
        return jsonify(Success=False, Message='Card code is required'), 400
    if not _CARD_CODE_PATTERN.fullmatch(card_code):
        _record_card_attempt(user_id=user_id, ip=ip, card_code=card_code, success=False, reason='format')
        db.session.commit()
        return jsonify(Success=False, Message='Invalid or unavailable card key'), 400

    code_hash = ActivationCard.hash_code(card_code)
    card = (
        ActivationCard.query.filter_by(code_hash=code_hash, is_deleted=False)
        .with_for_update()
        .first()
    )
    if not card:
        _record_card_attempt(user_id=user_id, ip=ip, card_code=card_code, success=False, reason='not_found')
        db.session.commit()
        return jsonify(Success=False, Message='Invalid or unavailable card key'), 400
    if card.is_disabled:
        _record_card_attempt(user_id=user_id, ip=ip, card_code=card_code, success=False, reason='disabled')
        db.session.commit()
        return jsonify(Success=False, Message='Invalid or unavailable card key'), 400

    duration_days = card.duration_days_effective
    if duration_days <= 0:
        _record_card_attempt(user_id=user_id, ip=ip, card_code=card_code, success=False, reason='duration')
        db.session.commit()
        return jsonify(Success=False, Message='Invalid or unavailable card key'), 400

    membership, record, consume_reason = _consume_card_for_user_membership(card, user_id)
    if consume_reason:
        _record_card_attempt(user_id=user_id, ip=ip, card_code=card_code, success=False, reason=consume_reason)
        db.session.commit()
        return jsonify(Success=False, Message='Invalid or unavailable card key'), 400

    _record_card_attempt(user_id=user_id, ip=ip, card_code=card_code, success=True, reason='ok')

    db.session.commit()

    expire_at = membership.expire_at
    if expire_at.tzinfo is None:
        expire_at = expire_at.replace(tzinfo=timezone.utc)

    duration_value = card.duration_value_snapshot or (card.category.duration_value if card.category else None)
    duration_unit = card.duration_unit_snapshot or (card.category.duration_unit if card.category else None)

    return jsonify(Success=True, Message='Activated', Data={
        'CardType': card.card_name_snapshot or (card.category.name if card.category else ''),
        'DurationValue': duration_value,
        'DurationUnit': duration_unit,
        'DurationDays': duration_days,
        'StartDate': record.start_date.strftime('%Y-%m-%d'),
        'EndDate': record.end_date.strftime('%Y-%m-%d'),
        'ExpireAt': expire_at.strftime('%Y-%m-%dT%H:%M:%SZ'),
    })


# ─── API：获取会员套餐列表（展示给用户，供其转账后截图告知管理员）────────────────

@membership_bp.route('/plans', methods=['GET'])
@jwt_required
def list_plans():
    """GET /api/membership/plans — unified card categories for purchase/activation"""
    plans = ActivationCardCategory.query.filter_by(is_active=True, is_deleted=False)\
        .order_by(ActivationCardCategory.sort_order, ActivationCardCategory.price_yuan).all()
    return jsonify(Success=True, Data=[{
        'Id': p.id,
        'Name': p.name,
        'AmountYuan': float(p.price_yuan),
        'PriceYuan': float(p.price_yuan),
        'DurationValue': p.duration_value,
        'DurationUnit': p.duration_unit,
        'DurationLabel': p.duration_label_en,
        'DurationDays': p.duration_days,
        'Description': p.description,
    } for p in plans])


# ─── API：获取收款账户信息（展示给用户，供转账用）───────────────────────────────

@membership_bp.route('/paymentAccounts', methods=['GET'])
@jwt_required
def list_payment_accounts():
    """GET /api/membership/paymentAccounts — 返回收款账户（供用户查看）"""
    return jsonify(Success=True, Message='微信/支付宝激活已停用，请使用卡密激活', Data=[])
    accounts = PaymentAccount.query.filter_by(is_active=True, is_deleted=False).all()
    # 修改时间：2026-05-31  修改原因：返回商户通道信息，替代旧版收款码URL展示模式
    return jsonify(Success=True, Data=[{
        'Channel': a.channel,
        'ChannelName': a.channel_name,
        'PaymentMode': 'merchant_api',
        'MerchantReady': a.is_merchant_ready,
        'AccountName': a.account_name,
        'AccountNumber': a.account_number,
        'AppId': a.app_id,
        'NotifyUrl': a.notify_url,
        'QrCodeUrl': None,
        'Note': a.note,
    } for a in accounts])


@membership_bp.route('/records', methods=['GET'])
@jwt_required
def user_membership_records():
    """GET /api/membership/records — 当前用户激活记录（含卡密前后时长变化）"""
    # 修改时间：2026-05-31  修改原因：普通用户后台需要查看全部激活/卡密记录与时长变化明细
    user_id = g.jwt_user_id
    page = max(1, request.args.get('page', 1, type=int))
    per_page = min(max(1, request.args.get('per_page', 20, type=int)), 100)

    query = MembershipRecord.query.filter_by(user_id=user_id, is_deleted=False).order_by(MembershipRecord.id.desc())
    total = query.count()
    records = query.offset((page - 1) * per_page).limit(per_page).all()

    def _action_label(r):
        if r.activation_type == 'payment':
            return '充值激活'
        if r.activation_type == 'card':
            return '卡密激活'
        if r.activation_type == 'admin_grant':
            return '管理员授予'
        return r.activation_type or '-'

    data = []
    for r in records:
        action_time = r.create_date_time or datetime.now(timezone.utc)
        start_date = r.start_date
        end_date = r.end_date
        before_days = _calc_remaining_days(action_time, start_date)
        after_days = _calc_remaining_days(action_time, end_date)
        change_days = round(after_days - before_days, 2)

        card_name = None
        if r.ref_card:
            card_name = r.ref_card.card_name_snapshot or (r.ref_card.category.name if r.ref_card.category else None)

        payment_channel = None
        payment_channel_label = '-'
        amount_yuan = None
        order_no = None
        if r.ref_order:
            payment_channel = r.ref_order.channel
            payment_channel_label = {'wechat': '微信支付', 'alipay': '支付宝支付'}.get(payment_channel, payment_channel or '-')
            amount_yuan = float(r.ref_order.amount_cent or 0) / 100.0
            order_no = r.ref_order.order_no

        data.append({
            'Id': r.id,
            'ActionType': r.activation_type,
            'ActionLabel': _action_label(r),
            'DurationDays': r.duration_days,
            'StartDate': start_date.strftime('%Y-%m-%d %H:%M:%S') if start_date else None,
            'EndDate': end_date.strftime('%Y-%m-%d %H:%M:%S') if end_date else None,
            'BeforeRemainingDays': before_days,
            'AfterRemainingDays': after_days,
            'ChangeDays': change_days,
            'CardType': card_name,
            'CardId': r.ref_card.id if r.ref_card else None,
            'PaymentChannel': payment_channel,
            'PaymentChannelLabel': payment_channel_label,
            'AmountYuan': amount_yuan,
            'OrderNo': order_no,
            'ActionTime': action_time.strftime('%Y-%m-%d %H:%M:%S') if action_time else None,
            'Note': r.note or '',
        })

    return jsonify(Success=True, Data={
        'Total': total,
        'Page': page,
        'PerPage': per_page,
        'Items': data,
    })
