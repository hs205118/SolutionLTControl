# 修改时间：2026-05-31  修改原因：新增卡密防暴力、mockPaid管控、订单幂等等安全回归测试
import uuid
from datetime import datetime, timezone
import pytest

from extensions import db
from models.device import BillingOrder
from models.membership import MembershipRecord, PaymentAccount
from billing.service import BillingService, BillingError, CallbackResult
from tests.conftest import register_and_login


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _admin_login(client):
    r = client.post('/login', data={'login_name': 'admin', 'password': 'admin123'}, follow_redirects=False)
    assert r.status_code in (302, 303)


def test_card_activation_bruteforce_is_rate_limited(client, app):
    with app.app_context():
        _, token = register_and_login(client)

    fail_limit = int(app.config.get('CARD_ACTIVATE_FAIL_LIMIT', 5))
    last_status = None
    for i in range(fail_limit + 1):
        r = client.post(
            '/api/membership/activateCard',
            json={'CardCode': f'INVALID-CARD-{i:04d}'},
            headers=_auth_header(token),
        )
        last_status = r.status_code

    assert last_status == 429


def test_mock_paid_is_blocked_when_disabled(client, app):
    with app.app_context():
        _, token = register_and_login(client)
        app.config['TESTING'] = False
        app.config['BILLING_ENABLE_MOCK_PAID'] = False

    uid = int(client.get('/api/auth/authToken', headers=_auth_header(token)).get_json()['UserId'])

    order_no = f'ORDSECMOCK{uuid.uuid4().hex[:12].upper()}'

    with app.app_context():
        order = BillingOrder(
            user_id=uid,
            order_no=order_no,
            channel='wechat',
            duration_days_snapshot=30,
            subject='security-test',
            amount_cent=100,
            status='created',
        )
        db.session.add(order)
        db.session.commit()

    r = client.post('/api/billing/mockPaid', json={'OrderNo': order_no}, headers=_auth_header(token))
    assert r.status_code == 403

    with app.app_context():
        app.config['TESTING'] = True


def test_mock_paid_is_idempotent_and_does_not_double_activate(client, app):
    with app.app_context():
        _, token = register_and_login(client)

    uid = int(client.get('/api/auth/authToken', headers=_auth_header(token)).get_json()['UserId'])

    order_no = f'ORDSECIDEMP{uuid.uuid4().hex[:11].upper()}'

    with app.app_context():
        order = BillingOrder(
            user_id=uid,
            order_no=order_no,
            channel='wechat',
            duration_days_snapshot=30,
            subject='idempotent-test',
            amount_cent=100,
            status='created',
            create_date_time=datetime.now(timezone.utc),
        )
        db.session.add(order)
        db.session.commit()

    r1 = client.post('/api/billing/mockPaid', json={'OrderNo': order_no}, headers=_auth_header(token))
    assert r1.status_code == 200

    r2 = client.post('/api/billing/mockPaid', json={'OrderNo': order_no}, headers=_auth_header(token))
    assert r2.status_code == 400

    with app.app_context():
        order = BillingOrder.query.filter_by(order_no=order_no, is_deleted=False).first()
        assert order is not None
        assert order.status == 'paid'

        records = MembershipRecord.query.filter_by(ref_order_id=order.id, is_deleted=False).all()
        assert len(records) == 1


def test_admin_payment_secret_is_encrypted_at_rest(client, app):
    _admin_login(client)
    payload = {
        'channel': 'wechat',
        'account_name': 'SecTest',
        'account_number': '13800000000',
        'merchant_id': '1900000001',
        'app_id': 'wx1234567890abcdef',
        'notify_url': 'https://example.com/api/billing/wechat/notify',
        'gateway_url': '',
        'cert_serial_no': '1234567890ABCDEF1234567890ABCDEF12345678',
        'api_v3_key': '0123456789abcdef0123456789abcdef',
        'merchant_private_key_pem': '-----BEGIN PRIVATE KEY-----\nMIIBfake\n-----END PRIVATE KEY-----',
        'platform_public_key_pem': '-----BEGIN PUBLIC KEY-----\nMFwwfake\n-----END PUBLIC KEY-----',
        'note': 'security test',
        'is_active': True,
    }
    r = client.post('/api/admin/membership/payment-accounts', json=payload)
    data = r.get_json() or {}
    assert data.get('flag'), data

    with app.app_context():
        acc = PaymentAccount.query.filter_by(id=int(data['id']), is_deleted=False).first()
        assert acc is not None
        assert (acc.api_v3_key or '').startswith('enc:v1:')
        assert (acc.merchant_private_key_pem or '').startswith('enc:v1:')


def test_notify_failures_trigger_temporary_ip_block(client):
    for i in range(3):
        r = client.post('/api/billing/alipay/notify', data={'notify_id': f'n-{i}'})
        assert r.status_code in (400, 404)

    r_blocked = client.post('/api/billing/alipay/notify', data={'notify_id': 'n-block'})
    assert r_blocked.status_code == 403


def test_expired_order_callback_rejected_without_activation(client, app):
    with app.app_context():
        _, token = register_and_login(client)
    uid = int(client.get('/api/auth/authToken', headers=_auth_header(token)).get_json()['UserId'])
    order_no = f'ORDEXP{uuid.uuid4().hex[:14].upper()}'

    with app.app_context():
        order = BillingOrder(
            user_id=uid,
            order_no=order_no,
            channel='wechat',
            duration_days_snapshot=30,
            subject='expire-test',
            amount_cent=100,
            status='created',
            order_expire_at=datetime(2000, 1, 1, tzinfo=timezone.utc),
        )
        db.session.add(order)
        db.session.commit()

        with pytest.raises(BillingError) as exc:
            BillingService.complete_order_paid(
                order,
                CallbackResult(
                    order_no=order_no,
                    external_trade_no='TX-EXPIRED-1',
                    paid_amount_cent=100,
                    raw_payload={'test': True},
                ),
            )
        assert 'expired' in exc.value.message

        latest = BillingOrder.query.filter_by(order_no=order_no, is_deleted=False).first()
        assert latest.status == 'expired'

        records = MembershipRecord.query.filter_by(ref_order_id=latest.id, is_deleted=False).all()
        assert len(records) == 0
