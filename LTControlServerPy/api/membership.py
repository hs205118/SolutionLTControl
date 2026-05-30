# 修改时间：2026-05-30  修改原因：新增用户侧会员接口（查看状态、激活卡激活、查询套餐）
from datetime import datetime, timedelta, timezone
from flask import Blueprint, jsonify, request, g
from extensions import db
from utils import jwt_required
from models.membership import (
    ActivationCard, MembershipPlan, MembershipRecord,
    UserMembership, PaymentAccount,
)

membership_bp = Blueprint('membership', __name__)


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
    card_code = (body.get('CardCode') or '').strip()
    if not card_code:
        return jsonify(Success=False, Message='激活卡号不能为空'), 400

    code_hash = ActivationCard.hash_code(card_code)
    card = ActivationCard.query.filter_by(code_hash=code_hash, is_deleted=False).first()
    if not card:
        return jsonify(Success=False, Message='激活卡无效，请检查卡号是否正确'), 400
    if card.is_used:
        return jsonify(Success=False, Message='该激活卡已被使用，不可重复激活'), 400

    user_id = g.jwt_user_id
    duration_days = card.category.duration_days

    # 标记卡已使用
    card.is_used = True
    card.used_by_user_id = user_id
    card.used_at = datetime.now(timezone.utc)

    membership, record = _extend_membership(
        user_id=user_id,
        duration_days=duration_days,
        activation_type='card',
        ref_card_id=card.id,
        note=f'激活卡类别：{card.category.name}',
    )

    db.session.commit()

    expire_at = membership.expire_at
    if expire_at.tzinfo is None:
        expire_at = expire_at.replace(tzinfo=timezone.utc)

    return jsonify(Success=True, Message='激活成功', Data={
        'DurationDays': duration_days,
        'StartDate': record.start_date.strftime('%Y-%m-%d'),
        'EndDate': record.end_date.strftime('%Y-%m-%d'),
        'ExpireAt': expire_at.strftime('%Y-%m-%dT%H:%M:%SZ'),
    })


# ─── API：获取会员套餐列表（展示给用户，供其转账后截图告知管理员）────────────────

@membership_bp.route('/plans', methods=['GET'])
@jwt_required
def list_plans():
    """GET /api/membership/plans — 返回所有启用的收费套餐"""
    plans = MembershipPlan.query.filter_by(is_active=True, is_deleted=False)\
        .order_by(MembershipPlan.sort_order, MembershipPlan.amount_yuan).all()
    return jsonify(Success=True, Data=[{
        'Id': p.id,
        'Name': p.name,
        'AmountYuan': float(p.amount_yuan),
        'DurationDays': p.duration_days,
        'Description': p.description,
    } for p in plans])


# ─── API：获取收款账户信息（展示给用户，供转账用）───────────────────────────────

@membership_bp.route('/paymentAccounts', methods=['GET'])
@jwt_required
def list_payment_accounts():
    """GET /api/membership/paymentAccounts — 返回收款账户（供用户查看）"""
    accounts = PaymentAccount.query.filter_by(is_active=True, is_deleted=False).all()
    return jsonify(Success=True, Data=[{
        'Channel': a.channel,
        'ChannelName': a.channel_name,
        'AccountName': a.account_name,
        'AccountNumber': a.account_number,
        'QrCodeUrl': a.qr_code_url,
        'Note': a.note,
    } for a in accounts])
