"""Billing service for merchant payment channels."""

# 修改时间：2026-05-31  修改原因：新增微信/支付宝商户下单、回调验签、支付成功自动激活会员逻辑
import base64
import json
import secrets
import time
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from decimal import Decimal, ROUND_HALF_UP
from urllib import parse, request
from flask import current_app

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from extensions import db
from models.device import BillingOrder
from models.membership import MembershipRecord, UserMembership
from billing.crypto import decrypt_sensitive_text


class BillingError(Exception):
    def __init__(self, message: str, status_code: int = 400):
        super().__init__(message)
        self.message = message
        self.status_code = status_code


@dataclass
class ProviderOrderResult:
    order_no: str
    channel: str
    provider_payload: dict


@dataclass
class CallbackResult:
    order_no: str
    external_trade_no: str
    paid_amount_cent: int
    raw_payload: dict
    provider_app_id: str = ''
    provider_merchant_id: str = ''
    provider_seller_id: str = ''


class BillingService:
    @staticmethod
    def _decrypt_secret(value: str) -> str:
        seed = current_app.config.get('PAYMENT_FIELD_ENCRYPTION_KEY', current_app.config.get('SECRET_KEY', ''))
        return decrypt_sensitive_text(value, seed)

    @staticmethod
    def _to_amount_yuan(amount_cent: int) -> str:
        return str((Decimal(amount_cent) / Decimal(100)).quantize(Decimal('0.01'), rounding=ROUND_HALF_UP))

    @staticmethod
    def _load_private_key(private_key_pem: str):
        return serialization.load_pem_private_key(
            private_key_pem.encode('utf-8'),
            password=None,
        )

    @staticmethod
    def _load_public_key(public_key_pem: str):
        return serialization.load_pem_public_key(public_key_pem.encode('utf-8'))

    @staticmethod
    def _http_json_post(url: str, headers: dict, body: dict) -> dict:
        data = json.dumps(body, separators=(',', ':')).encode('utf-8')
        req = request.Request(url=url, data=data, headers=headers, method='POST')
        try:
            with request.urlopen(req, timeout=15) as resp:
                raw = resp.read().decode('utf-8')
                if not raw:
                    return {}
                return json.loads(raw)
        except Exception as exc:
            raise BillingError(f'provider request failed: {exc}', 502) from exc

    @staticmethod
    def _http_form_post(url: str, payload: dict) -> dict:
        data = parse.urlencode(payload).encode('utf-8')
        req = request.Request(
            url=url,
            data=data,
            headers={'Content-Type': 'application/x-www-form-urlencoded'},
            method='POST',
        )
        try:
            with request.urlopen(req, timeout=15) as resp:
                raw = resp.read().decode('utf-8')
                if not raw:
                    return {}
                return json.loads(raw)
        except Exception as exc:
            raise BillingError(f'provider request failed: {exc}', 502) from exc

    @staticmethod
    def _wechat_sign_message(private_key_pem: str, message: str) -> str:
        key = BillingService._load_private_key(private_key_pem)
        signature = key.sign(
            message.encode('utf-8'),
            padding.PKCS1v15(),
            hashes.SHA256(),
        )
        return base64.b64encode(signature).decode('utf-8')

    @staticmethod
    def _wechat_auth_header(account, method: str, url_path_with_query: str, body_text: str) -> str:
        ts = str(int(time.time()))
        nonce = secrets.token_hex(16)
        message = f'{method}\n{url_path_with_query}\n{ts}\n{nonce}\n{body_text}\n'
        merchant_private_key = BillingService._decrypt_secret(account.merchant_private_key_pem)
        signature = BillingService._wechat_sign_message(merchant_private_key, message)
        return (
            'WECHATPAY2-SHA256-RSA2048 '
            f'mchid="{account.merchant_id}",'
            f'nonce_str="{nonce}",'
            f'timestamp="{ts}",'
            f'serial_no="{account.cert_serial_no}",'
            f'signature="{signature}"'
        )

    @staticmethod
    def create_wechat_native_order(order: BillingOrder, account) -> ProviderOrderResult:
        endpoint = 'https://api.mch.weixin.qq.com/v3/pay/transactions/native'
        body = {
            'appid': account.app_id,
            'mchid': account.merchant_id,
            'description': order.subject,
            'out_trade_no': order.order_no,
            'notify_url': account.notify_url,
            'amount': {
                'total': int(order.amount_cent),
                'currency': 'CNY',
            },
        }
        if order.order_expire_at:
            expire_at = order.order_expire_at
            if expire_at.tzinfo is None:
                expire_at = expire_at.replace(tzinfo=timezone.utc)
            body['time_expire'] = expire_at.strftime('%Y-%m-%dT%H:%M:%SZ')
        body_text = json.dumps(body, separators=(',', ':'))
        parsed = parse.urlparse(endpoint)
        path_with_query = parsed.path if not parsed.query else f'{parsed.path}?{parsed.query}'
        auth_header = BillingService._wechat_auth_header(account, 'POST', path_with_query, body_text)
        resp = BillingService._http_json_post(
            endpoint,
            headers={
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'Authorization': auth_header,
            },
            body=body,
        )
        if not resp.get('code_url'):
            raise BillingError(f'wechat order create failed: {resp}', 502)
        return ProviderOrderResult(order_no=order.order_no, channel='wechat', provider_payload=resp)

    @staticmethod
    def _alipay_sign_content(params: dict) -> str:
        pairs = []
        for k in sorted(params.keys()):
            v = params.get(k)
            if v is None or v == '' or k in ('sign',):
                continue
            pairs.append(f'{k}={v}')
        return '&'.join(pairs)

    @staticmethod
    def _alipay_sign(private_key_pem: str, params: dict) -> str:
        content = BillingService._alipay_sign_content(params)
        key = BillingService._load_private_key(private_key_pem)
        signature = key.sign(content.encode('utf-8'), padding.PKCS1v15(), hashes.SHA256())
        return base64.b64encode(signature).decode('utf-8')

    @staticmethod
    def create_alipay_precreate_order(order: BillingOrder, account) -> ProviderOrderResult:
        gateway_url = account.gateway_url or 'https://openapi.alipay.com/gateway.do'
        timeout_express = '15m'
        if order.order_expire_at:
            exp = order.order_expire_at
            if exp.tzinfo is None:
                exp = exp.replace(tzinfo=timezone.utc)
            remain_seconds = int((exp - datetime.now(timezone.utc)).total_seconds())
            if remain_seconds > 0:
                minutes = max(1, min(60, remain_seconds // 60))
                timeout_express = f'{minutes}m'
        biz_content = {
            'out_trade_no': order.order_no,
            'total_amount': BillingService._to_amount_yuan(order.amount_cent),
            'subject': order.subject,
            'timeout_express': timeout_express,
        }
        params = {
            'app_id': account.app_id,
            'method': 'alipay.trade.precreate',
            'format': 'JSON',
            'charset': 'utf-8',
            'sign_type': 'RSA2',
            'timestamp': datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
            'version': '1.0',
            'notify_url': account.notify_url,
            'biz_content': json.dumps(biz_content, ensure_ascii=False, separators=(',', ':')),
        }
        merchant_private_key = BillingService._decrypt_secret(account.merchant_private_key_pem)
        params['sign'] = BillingService._alipay_sign(merchant_private_key, params)
        resp = BillingService._http_form_post(gateway_url, params)
        payload = resp.get('alipay_trade_precreate_response') or {}
        if payload.get('code') != '10000' or not payload.get('qr_code'):
            raise BillingError(f'alipay order create failed: {payload}', 502)
        return ProviderOrderResult(order_no=order.order_no, channel='alipay', provider_payload=payload)

    @staticmethod
    def create_provider_order(order: BillingOrder, account) -> ProviderOrderResult:
        if order.channel == 'wechat':
            return BillingService.create_wechat_native_order(order, account)
        if order.channel == 'alipay':
            return BillingService.create_alipay_precreate_order(order, account)
        raise BillingError('unsupported payment channel', 400)

    @staticmethod
    def verify_wechat_callback(account, raw_body: str, headers: dict) -> CallbackResult:
        signature = headers.get('Wechatpay-Signature') or headers.get('WECHATPAY-SIGNATURE')
        timestamp = headers.get('Wechatpay-Timestamp') or headers.get('WECHATPAY-TIMESTAMP')
        nonce = headers.get('Wechatpay-Nonce') or headers.get('WECHATPAY-NONCE')
        if not signature or not timestamp or not nonce:
            raise BillingError('wechat callback headers missing', 400)

        try:
            ts = int(timestamp)
        except Exception as exc:
            raise BillingError(f'wechat callback timestamp invalid: {exc}', 400) from exc
        now_ts = int(time.time())
        max_age = int(current_app.config.get('PAYMENT_NOTIFY_MAX_AGE_SECONDS', 300))
        if abs(now_ts - ts) > max_age:
            raise BillingError('wechat callback timestamp out of allowed window', 400)

        message = f'{timestamp}\n{nonce}\n{raw_body}\n'
        public_key = BillingService._load_public_key(account.platform_public_key_pem)
        try:
            public_key.verify(
                base64.b64decode(signature),
                message.encode('utf-8'),
                padding.PKCS1v15(),
                hashes.SHA256(),
            )
        except Exception as exc:
            raise BillingError(f'wechat callback signature invalid: {exc}', 400) from exc

        body = json.loads(raw_body or '{}')
        resource = body.get('resource') or {}
        ciphertext = resource.get('ciphertext')
        nonce_str = resource.get('nonce')
        associated_data = resource.get('associated_data', '')
        if not ciphertext or not nonce_str:
            raise BillingError('wechat callback resource missing', 400)

        api_v3_key = BillingService._decrypt_secret(account.api_v3_key)
        key = (api_v3_key or '').encode('utf-8')
        if len(key) != 32:
            raise BillingError('wechat api_v3_key invalid length (must be 32)', 500)

        aesgcm = AESGCM(key)
        try:
            plain = aesgcm.decrypt(
                nonce_str.encode('utf-8'),
                base64.b64decode(ciphertext),
                associated_data.encode('utf-8'),
            )
            payload = json.loads(plain.decode('utf-8'))
        except Exception as exc:
            raise BillingError(f'wechat callback decrypt failed: {exc}', 400) from exc

        if payload.get('trade_state') != 'SUCCESS':
            raise BillingError(f'wechat trade_state not SUCCESS: {payload.get("trade_state")}', 400)

        amount_total = int((payload.get('amount') or {}).get('total') or 0)
        return CallbackResult(
            order_no=(payload.get('out_trade_no') or '').strip(),
            external_trade_no=(payload.get('transaction_id') or '').strip(),
            paid_amount_cent=amount_total,
            raw_payload=payload,
            provider_app_id=(payload.get('appid') or '').strip(),
            provider_merchant_id=(payload.get('mchid') or '').strip(),
        )

    @staticmethod
    def _alipay_verify_signature(public_key_pem: str, params: dict) -> bool:
        sign = params.get('sign')
        if not sign:
            return False
        sign_content = BillingService._alipay_sign_content(params)
        key = BillingService._load_public_key(public_key_pem)
        try:
            key.verify(
                base64.b64decode(sign),
                sign_content.encode('utf-8'),
                padding.PKCS1v15(),
                hashes.SHA256(),
            )
            return True
        except Exception:
            return False

    @staticmethod
    def verify_alipay_callback(account, form_params: dict) -> CallbackResult:
        if not BillingService._alipay_verify_signature(account.platform_public_key_pem, form_params):
            raise BillingError('alipay callback signature invalid', 400)

        trade_status = (form_params.get('trade_status') or '').strip()
        if trade_status not in ('TRADE_SUCCESS', 'TRADE_FINISHED'):
            raise BillingError(f'alipay trade_status not success: {trade_status}', 400)

        out_trade_no = (form_params.get('out_trade_no') or '').strip()
        trade_no = (form_params.get('trade_no') or '').strip()
        total_amount = Decimal(str(form_params.get('total_amount') or '0'))
        paid_amount_cent = int((total_amount * Decimal('100')).quantize(Decimal('1'), rounding=ROUND_HALF_UP))

        return CallbackResult(
            order_no=out_trade_no,
            external_trade_no=trade_no,
            paid_amount_cent=paid_amount_cent,
            raw_payload=form_params,
            provider_app_id=(form_params.get('app_id') or '').strip(),
            provider_seller_id=(form_params.get('seller_id') or '').strip(),
        )

    @staticmethod
    def _extend_membership_from_paid_order(order: BillingOrder):
        duration_days = int(order.duration_days_snapshot or 0)
        if duration_days <= 0:
            raise BillingError('order duration is invalid', 500)

        now = datetime.now(timezone.utc)
        membership = UserMembership.query.filter_by(user_id=order.user_id, is_deleted=False).first()
        if not membership:
            membership = UserMembership(user_id=order.user_id)
            db.session.add(membership)

        current_expire = membership.expire_at
        if current_expire and current_expire.tzinfo is None:
            current_expire = current_expire.replace(tzinfo=timezone.utc)
        start_date = current_expire if current_expire and current_expire > now else now
        new_expire = start_date + timedelta(days=duration_days)

        membership.expire_at = new_expire
        db.session.add(MembershipRecord(
            user_id=order.user_id,
            activation_type='payment',
            duration_days=duration_days,
            start_date=start_date,
            end_date=new_expire,
            ref_order_id=order.id,
            note=f'Auto activated by {order.channel} callback',
        ))

    @staticmethod
    def complete_order_paid(order: BillingOrder, callback: CallbackResult, expected_payment_account=None):
        raise BillingError('微信/支付宝激活已停用，请使用卡密激活', 410)
        if not order.order_no:
            raise BillingError('order invalid', 500)
        if callback.order_no and callback.order_no != order.order_no:
            raise BillingError('callback order_no mismatch', 400)
        if order.status not in ('created', 'pending', 'paying', 'paid'):
            raise BillingError(f'order status not payable: {order.status}', 400)
        if callback.paid_amount_cent != int(order.amount_cent or 0):
            raise BillingError(
                f'paid amount mismatch: expected {order.amount_cent}, got {callback.paid_amount_cent}',
                400,
            )
        if order.order_expire_at:
            exp = order.order_expire_at
            if exp.tzinfo is None:
                exp = exp.replace(tzinfo=timezone.utc)
            if datetime.now(timezone.utc) > exp and order.status != 'paid':
                BillingOrder.query.filter(
                    BillingOrder.id == order.id,
                    BillingOrder.is_deleted.is_(False),
                    BillingOrder.status != 'paid',
                ).update({'status': 'expired'}, synchronize_session=False)
                db.session.commit()
                raise BillingError('order expired, reject activation', 400)
        if expected_payment_account is not None:
            if int(order.payment_account_id or 0) != int(expected_payment_account.id):
                raise BillingError('order payment account mismatch', 400)
            if callback.provider_app_id and expected_payment_account.app_id:
                if callback.provider_app_id != expected_payment_account.app_id:
                    raise BillingError('provider app_id mismatch', 400)
            if callback.provider_merchant_id and expected_payment_account.merchant_id:
                if callback.provider_merchant_id != expected_payment_account.merchant_id:
                    raise BillingError('provider merchant_id mismatch', 400)

        if order.status == 'paid':
            # 幂等：已支付订单重复回调直接忽略，避免重复激活。
            if callback.external_trade_no and order.external_trade_no and callback.external_trade_no != order.external_trade_no:
                raise BillingError('paid order external_trade_no mismatch', 400)
            return

        rows = BillingOrder.query.filter(
            BillingOrder.id == order.id,
            BillingOrder.is_deleted.is_(False),
            BillingOrder.status != 'paid',
        ).update({
            'status': 'paid',
            'paid_at': datetime.now(timezone.utc),
            'external_trade_no': callback.external_trade_no,
            'paid_amount_cent': callback.paid_amount_cent,
            'notify_raw': json.dumps(callback.raw_payload, ensure_ascii=False),
        }, synchronize_session=False)

        if rows == 0:
            latest = BillingOrder.query.filter_by(id=order.id, is_deleted=False).first()
            if latest and latest.status == 'paid':
                return
            raise BillingError('order state update conflict', 409)

        latest_order = BillingOrder.query.filter_by(id=order.id, is_deleted=False).first()
        BillingService._extend_membership_from_paid_order(latest_order)
        db.session.commit()
