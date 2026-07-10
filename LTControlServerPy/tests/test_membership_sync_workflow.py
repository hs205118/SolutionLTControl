# 修改时间：2026-05-31  修改原因：补充“注册-激活-连接同步-多设备并发”完整流程测试与权限边界校验
"""
会员与同步流程专项测试：
1) 未激活前禁止连接/同步
2) 管理员创建激活卡类别并批量生成激活卡
3) 用户激活后允许连接/同步
4) 同账号多设备并发上传时看板与设备列表同时刷新
5) 授权用户按权限查看/上传/导出
"""

import base64
import csv
import io
import uuid
from datetime import datetime, timezone

from extensions import db
from models.config import SystemConfig
from tests.conftest import (
    build_frame, make_relay_body, register_and_login,
    activate_device, start_measurement, save_measurement,
)


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


def _admin_login(client):
    r = client.post('/login', data={'login_name': 'admin', 'password': 'admin123'}, follow_redirects=False)
    assert r.status_code in (302, 303), f'admin login failed, got {r.status_code}'


def _create_card_category(client, name='E2E Monthly', duration_days=30,
                          duration_value=None, duration_unit='day', price_yuan=9.99) -> int:
    if duration_value is None:
        duration_value = duration_days
    r = client.post('/api/admin/membership/card-categories', json={
        'name': name,
        'duration_days': duration_days,
        'duration_value': duration_value,
        'duration_unit': duration_unit,
        'price_yuan': price_yuan,
        'description': 'pytest category',
    })
    data = r.get_json() or {}
    assert data.get('flag'), data
    return int(data['id'])


def _generate_card_code(client, category_id: int) -> str:
    r = client.post('/api/admin/membership/cards/generate', json={
        'category_id': category_id,
        'count': 1,
        'generation_note': 'pytest generated card',
    })
    data = r.get_json() or {}
    assert data.get('flag'), data

    csv_text = base64.b64decode(data['csv_base64']).decode('utf-8-sig')
    rows = list(csv.reader(io.StringIO(csv_text)))
    assert len(rows) >= 2
    return rows[1][1]


def _activate_card(client, token: str, card_code: str):
    r = client.post('/api/membership/activateCard', json={'CardCode': card_code}, headers=_auth_header(token))
    data = r.get_json() or {}
    assert r.status_code == 200 and data.get('Success'), data


def _enable_activation_code(app, enabled=True):
    with app.app_context():
        row = SystemConfig.query.filter_by(
            category='activation_settings',
            key='activation_code_enabled',
        ).first()
        if not row:
            row = SystemConfig(
                category='activation_settings',
                key='activation_code_enabled',
                description='pytest activation switch',
            )
            db.session.add(row)
        row.value = 'true' if enabled else 'false'
        db.session.commit()


def _activate_device_with_card(client, token: str, business_device_id: str, card_code: str):
    r = client.post(
        '/api/monitorBoard/activate',
        json={'BusinessDeviceId': business_device_id, 'CardCode': card_code},
        headers=_auth_header(token),
    )
    return r, r.get_json() or {}


class TestMembershipSyncWorkflow:
    def test_no_membership_blocks_manual_upload(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        r_dev = client.post('/api/deviceRegistry/createManualDevice', json={'Name': 'M-NoPay'}, headers=_auth_header(token))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']

        r_upload = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [{
                'DeviceCode': 1,
                'UnitCode': 1,
                'Value': 12.3,
                'ShowValue': '12.3',
                'DecimalPlaces': 1,
                'MeasuredAt': datetime.now(timezone.utc).isoformat(),
            }],
        }, headers=_auth_header(token))

        data = r_upload.get_json() or {}
        assert r_upload.status_code == 403
        assert data.get('Code') == 'DEVICE_MEMBERSHIP_REQUIRED'

    def test_no_membership_blocks_relay_upload(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        hw_id = f'HW_{uuid.uuid4().hex[:10]}'
        client.post('/api/deviceRegistry/bindRelay', json={'HardwareId': hw_id, 'Name': 'R-NoPay'}, headers=_auth_header(token))

        frame = build_frame(integer_value=1234, decimal_places=2)
        body = make_relay_body(hw_id, frame)
        r_upload = client.post('/api/relayIngest/upload', json=body)

        data = r_upload.get_json() or {}
        assert r_upload.status_code == 403
        assert data.get('Code') == 'DEVICE_MEMBERSHIP_REQUIRED'

    def test_admin_can_create_category_and_generate_card(self, client):
        _admin_login(client)
        category_id = _create_card_category(client, name='Pytest年卡', duration_days=365)
        card_code = _generate_card_code(client, category_id)
        assert card_code.startswith('LTMC-')

    def test_non_admin_cannot_manage_membership(self, client):
        r = client.post('/api/admin/membership/card-categories', json={'name': 'X', 'duration_days': 30})
        assert r.status_code in (302, 401)

    def test_activate_card_success_and_status_active(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(client, name='激活测试卡', duration_days=30)
        card_code = _generate_card_code(client, category_id)
        _activate_card(client, token, card_code)

        r_status = client.get('/api/membership/status', headers=_auth_header(token))
        data = r_status.get_json()['Data']
        assert data['IsActive'] is True
        assert data['EverActivated'] is True
        assert data['ExpireAt']

    def test_activate_card_cannot_reuse(self, client, app):
        with app.app_context():
            _, token_a = register_and_login(client)
            _, token_b = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(client, name='一次性卡', duration_days=30)
        card_code = _generate_card_code(client, category_id)

        _activate_card(client, token_a, card_code)
        r2 = client.post('/api/membership/activateCard', json={'CardCode': card_code}, headers=_auth_header(token_b))
        data2 = r2.get_json() or {}
        assert r2.status_code == 400
        assert not data2.get('Success')

    def test_tampered_card_key_is_rejected(self, client, app):
        # 修改时间：2026-05-31  修改原因：新增离线卡密防篡改回归测试，确保修改卡信息后激活失败
        with app.app_context():
            _, token = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(
            client,
            name='TamperProof Yearly',
            duration_value=1,
            duration_unit='year',
            duration_days=365,
            price_yuan=199.00,
        )
        card_code = _generate_card_code(client, category_id)
        assert '-Y-1-' in card_code

        tampered = card_code.replace('-Y-1-', '-Y-2-', 1)
        r = client.post('/api/membership/activateCard', json={'CardCode': tampered}, headers=_auth_header(token))
        data = r.get_json() or {}
        assert r.status_code == 400
        assert not data.get('Success')
        assert data.get('Message') == 'Invalid or unavailable card key'

    def test_disable_issued_card_blocks_activation(self, client, app):
        # 修改时间：2026-05-31  修改原因：验证管理员可按卡密禁用单张卡，且被禁用后无法再激活
        with app.app_context():
            _, token = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(
            client,
            name='Revocation Monthly',
            duration_value=1,
            duration_unit='month',
            duration_days=30,
            price_yuan=19.90,
        )
        card_code = _generate_card_code(client, category_id)

        r_disable = client.post('/api/admin/membership/cards/disable', json={
            'card_code': card_code,
            'reason': 'Customer refund',
        })
        d_disable = r_disable.get_json() or {}
        assert d_disable.get('flag'), d_disable

        r_use = client.post('/api/membership/activateCard', json={'CardCode': card_code}, headers=_auth_header(token))
        d_use = r_use.get_json() or {}
        assert r_use.status_code == 400
        assert not d_use.get('Success')
        assert d_use.get('Message') == 'Invalid or unavailable card key'

    def test_disable_category_blocks_generation(self, client):
        # 修改时间：2026-05-31  修改原因：验证某个激活类型只能禁用，禁用后不可再生成新卡
        _admin_login(client)
        category_id = _create_card_category(client, name='Temporary Day Pass', duration_value=3, duration_unit='day', duration_days=3, price_yuan=2.00)

        r_disable = client.delete(f'/api/admin/membership/card-categories/{category_id}')
        d_disable = r_disable.get_json() or {}
        assert d_disable.get('flag'), d_disable

        r_generate = client.post('/api/admin/membership/cards/generate', json={
            'category_id': category_id,
            'count': 1,
            'generation_note': 'pytest disabled category',
        })
        d_generate = r_generate.get_json() or {}
        assert not d_generate.get('flag')
        assert d_generate.get('msg') == 'Category is disabled'

    def test_activation_record_and_card_usage_are_visible_in_admin(self, client, app):
        # 修改时间：2026-05-31  修改原因：补齐“生成激活卡并激活后，后台激活记录与卡状态可查询”的回归断言
        with app.app_context():
            _, token = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(client, name='记录校验卡', duration_days=30)

        r_generate = client.post('/api/admin/membership/cards/generate', json={
            'category_id': category_id,
            'count': 1,
            'generation_note': 'pytest record card',
        })
        gen_data = r_generate.get_json() or {}
        assert gen_data.get('flag'), gen_data
        batch_tag = gen_data['batch_tag']

        csv_text = base64.b64decode(gen_data['csv_base64']).decode('utf-8-sig')
        rows = list(csv.reader(io.StringIO(csv_text)))
        card_code = rows[1][1]

        _activate_card(client, token, card_code)

        r_user = client.get('/api/auth/authToken', headers=_auth_header(token))
        user_id = r_user.get_json()['UserId']

        r_records = client.get('/api/admin/membership/records', query_string={
            'user_id': user_id,
            'page': 1,
            'per_page': 20,
        })
        records_data = r_records.get_json() or {}
        assert records_data.get('flag'), records_data
        assert records_data.get('total', 0) >= 1
        latest = records_data['data'][0]
        assert latest['activation_type'] == '激活卡'
        assert latest['duration_days'] == 30

        r_cards = client.get('/api/admin/membership/cards', query_string={
            'category_id': category_id,
            'batch_tag': batch_tag,
            'page': 1,
            'per_page': 20,
        })
        cards_data = r_cards.get_json() or {}
        assert cards_data.get('flag'), cards_data
        assert cards_data.get('total', 0) >= 1
        used_card = cards_data['data'][0]
        assert used_card['is_used'] is True
        assert used_card['used_by']
        assert used_card['used_at']

    def test_card_quota_allows_same_device_multiple_usage_and_shows_detail(self, client, app):
        _enable_activation_code(app, True)
        try:
            with app.app_context():
                _, token = register_and_login(client)

            _admin_login(client)
            category_id = _create_card_category(
                client,
                name='两设备额度卡',
                duration_value=7,
                duration_unit='day',
                duration_days=7,
            )
            r_generate = client.post('/api/admin/membership/cards/generate', json={
                'category_id': category_id,
                'count': 2,
                'generation_note': 'pytest quota card',
            })
            gen_data = r_generate.get_json() or {}
            assert gen_data.get('flag'), gen_data
            assert gen_data['activation_limit'] == 2
            assert gen_data['card_code'].startswith('LTMC-2-D-7-')
            card_code = gen_data['card_code']

            bids = []
            for idx in range(3):
                r_dev = client.post(
                    '/api/deviceRegistry/createManualDevice',
                    json={'Name': f'M-Quota-{idx}'},
                    headers=_auth_header(token),
                )
                bids.append(r_dev.get_json()['Data']['BusinessDeviceId'])

            r1, d1 = _activate_device_with_card(client, token, bids[0], card_code)
            assert r1.status_code == 200 and d1.get('Success'), d1
            r2, d2 = _activate_device_with_card(client, token, bids[0], card_code)
            assert r2.status_code == 200 and d2.get('Success'), d2
            r3, d3 = _activate_device_with_card(client, token, bids[1], card_code)
            assert r3.status_code == 400
            assert not d3.get('Success')
            assert '数量已用完' in d3.get('Message', '')

            r_cards = client.get('/api/admin/membership/cards/search', query_string={
                'query': card_code,
                'page': 1,
                'per_page': 20,
            })
            cards_data = r_cards.get_json() or {}
            assert cards_data.get('flag'), cards_data
            card_row = cards_data['data'][0]
            assert card_row['activation_limit'] == 2
            assert card_row['used_count'] == 2
            assert card_row['remaining_count'] == 0
            assert card_row['status'] == 'used_up'
            assert card_row['generation_note'] == 'pytest quota card'
            assert card_row['card_code'] == card_code

            r_note_search = client.get('/api/admin/membership/cards/search', query_string={
                'query': 'quota card',
                'page': 1,
                'per_page': 20,
            })
            note_search_data = r_note_search.get_json() or {}
            assert note_search_data.get('flag'), note_search_data
            assert any(row['generation_note'] == 'pytest quota card' for row in note_search_data['data'])

            r_update = client.post(f"/api/admin/membership/cards/{card_row['id']}", json={
                'activation_limit': 2,
                'admin_note': 'pytest admin note',
            })
            update_data = r_update.get_json() or {}
            assert update_data.get('flag'), update_data

            r_admin_note_search = client.get('/api/admin/membership/cards/search', query_string={
                'query': 'admin note',
                'page': 1,
                'per_page': 20,
            })
            admin_note_search_data = r_admin_note_search.get_json() or {}
            assert admin_note_search_data.get('flag'), admin_note_search_data
            assert any(row['id'] == card_row['id'] for row in admin_note_search_data['data'])

            r_detail = client.get(f"/api/admin/membership/cards/{card_row['id']}/detail")
            detail = r_detail.get_json() or {}
            assert detail.get('flag'), detail
            assert len(detail['data']['usages']) == 2
            assert [u['business_device_id'] for u in detail['data']['usages']].count(bids[0]) == 2
        finally:
            _enable_activation_code(app, False)

    def test_activated_user_can_sync_manual_data(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(client, name='直连卡', duration_days=30)
        card_code = _generate_card_code(client, category_id)
        _activate_card(client, token, card_code)

        r_dev = client.post('/api/deviceRegistry/createManualDevice', json={'Name': 'M-Activated'}, headers=_auth_header(token))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)

        r_upload = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [{
                'DeviceCode': 1,
                'UnitCode': 1,
                'Value': 23.45,
                'ShowValue': '23.45',
                'DecimalPlaces': 2,
                'MeasuredAt': datetime.now(timezone.utc).isoformat(),
            }],
        }, headers=_auth_header(token))
        assert r_upload.get_json()['Success']

        r_stream = client.get(f'/api/measurement/stream/{bid}', headers=_auth_header(token))
        values = [x['Value'] for x in r_stream.get_json()['Data']]
        assert 23.45 in values

    def test_activated_user_can_sync_relay_data(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(client, name='中转卡', duration_days=30)
        card_code = _generate_card_code(client, category_id)
        _activate_card(client, token, card_code)

        hw_id = f'IMEI_{uuid.uuid4().hex[:12]}'
        r_bind = client.post('/api/deviceRegistry/bindRelay', json={'HardwareId': hw_id, 'Name': 'Relay-Activated'}, headers=_auth_header(token))
        bid = r_bind.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)
        session = start_measurement(client, token, bid)

        frame = build_frame(device_code=0x01, unit_code=0x01, integer_value=456, decimal_places=2)
        body = make_relay_body(hw_id, frame)
        r_upload = client.post('/api/relayIngest/upload', json=body)
        assert r_upload.get_json()['Success']

        # 修改时间：2026-07-10  修改原因：远程包在测量中只缓存，保存报告后才能从持久化测量流查询。
        save_measurement(client, token, session['Data']['SessionId'], '中转同步报告')

        r_stream = client.get(f'/api/measurement/stream/{bid}', headers=_auth_header(token))
        values = [x['Value'] for x in r_stream.get_json()['Data']]
        assert 4.56 in values

    def test_same_account_multi_devices_refresh_together(self, client, app):
        with app.app_context():
            user_code, token_a = register_and_login(client)

        # 同一账号双 token（模拟多端同时在线）
        r_login2 = client.post('/api/auth/login', json={'UserCode': user_code, 'UserPwd': 'TestPass1234!'})
        token_b = r_login2.get_json()['Token']

        _admin_login(client)
        category_id = _create_card_category(client, name='并发卡', duration_days=30)
        card_code = _generate_card_code(client, category_id)
        _activate_card(client, token_a, card_code)

        hw_1 = f'IMEI_A_{uuid.uuid4().hex[:8]}'
        hw_2 = f'IMEI_B_{uuid.uuid4().hex[:8]}'
        r1 = client.post('/api/deviceRegistry/bindRelay', json={'HardwareId': hw_1, 'Name': 'R1'}, headers=_auth_header(token_a))
        r2 = client.post('/api/deviceRegistry/bindRelay', json={'HardwareId': hw_2, 'Name': 'R2'}, headers=_auth_header(token_b))
        bid1 = r1.get_json()['Data']['BusinessDeviceId']
        bid2 = r2.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token_a, bid1)
        activate_device(client, token_b, bid2)
        session1 = start_measurement(client, token_a, bid1)
        session2 = start_measurement(client, token_b, bid2)

        # 交错上传，模拟“同时刷新”
        for iv in (100, 101, 102):
            client.post('/api/relayIngest/upload', json=make_relay_body(hw_1, build_frame(integer_value=iv, decimal_places=1)))
            client.post('/api/relayIngest/upload', json=make_relay_body(hw_2, build_frame(integer_value=iv + 50, decimal_places=1)))

        # 修改时间：2026-07-10  修改原因：设备列表的持久化包数在报告保存时更新，
        # 先保存两个会话再断言多端看到一致的包数。
        save_measurement(client, token_a, session1['Data']['SessionId'], '并发报告-1')
        save_measurement(client, token_b, session2['Data']['SessionId'], '并发报告-2')

        r_latest = client.get('/api/dashboard/latest?limit=100')
        rows = r_latest.get_json()['Data']['rows']
        hw_ids = [x['hardwareId'] for x in rows]
        assert hw_1 in hw_ids and hw_2 in hw_ids

        r_devices = client.get('/api/deviceRegistry/myDevices', headers=_auth_header(token_a))
        rows_dev = {x['BusinessDeviceId']: x for x in r_devices.get_json()['Data']}
        assert rows_dev[bid1]['TotalPackets'] >= 3
        assert rows_dev[bid2]['TotalPackets'] >= 3

    def test_granted_user_without_measure_permission_cannot_upload(self, client, app):
        with app.app_context():
            _, token_owner = register_and_login(client)
            _, token_guest = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(client, name='权限卡', duration_days=30)
        card_code = _generate_card_code(client, category_id)
        _activate_card(client, token_owner, card_code)

        owner_uid = client.get('/api/auth/authToken', headers=_auth_header(token_owner)).get_json()['UserId']
        guest_uid = client.get('/api/auth/authToken', headers=_auth_header(token_guest)).get_json()['UserId']
        assert owner_uid != guest_uid

        r_dev = client.post('/api/deviceRegistry/createManualDevice', json={'Name': 'PermissionDevice'}, headers=_auth_header(token_owner))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token_owner, bid)

        client.post('/api/entitlement/grantDeviceAccess', json={
            'BusinessDeviceId': bid,
            'TargetUserId': guest_uid,
            'CanView': True,
            'CanMeasure': False,
            'CanDelete': False,
            'CanDownload': False,
        }, headers=_auth_header(token_owner))

        r_upload_guest = client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [{
                'DeviceCode': 1,
                'UnitCode': 1,
                'Value': 1.1,
                'ShowValue': '1.1',
                'DecimalPlaces': 1,
                'MeasuredAt': datetime.now(timezone.utc).isoformat(),
            }],
        }, headers=_auth_header(token_guest))
        assert r_upload_guest.status_code == 403

    def test_legacy_export_path_still_available(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        _admin_login(client)
        category_id = _create_card_category(client, name='导出卡', duration_days=30)
        card_code = _generate_card_code(client, category_id)
        _activate_card(client, token, card_code)

        r_dev = client.post('/api/deviceRegistry/createManualDevice', json={'Name': 'ExportDevice'}, headers=_auth_header(token))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']
        activate_device(client, token, bid)
        client.post('/api/measurement/upload', json={
            'BusinessDeviceId': bid,
            'Measurements': [{
                'DeviceCode': 1,
                'UnitCode': 1,
                'Value': 8.8,
                'ShowValue': '8.8',
                'DecimalPlaces': 1,
                'MeasuredAt': datetime.now(timezone.utc).isoformat(),
            }],
        }, headers=_auth_header(token))

        r_export = client.get(f'/api/measurement/stream/{bid}/export', headers=_auth_header(token))
        assert r_export.status_code == 200
        assert 'text/csv' in r_export.content_type

    def test_dashboard_stream_endpoint_works(self, client):
        r = client.get('/api/dashboard/stream')
        assert r.status_code == 200
        assert 'text/event-stream' in r.content_type

    def test_dashboard_latest_invalid_limit_returns_400(self, client):
        r = client.get('/api/dashboard/latest?limit=abc')
        assert r.status_code == 400

    def test_invalid_hex_payload_returns_400_not_500(self, client):
        body = {
            'HardwareId': f'HW_{uuid.uuid4().hex[:8]}',
            'PayloadHex': 'ZZZZ',
            'Timestamp': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
            'Signature': 'a' * 64,
        }
        r = client.post('/api/relayIngest/upload', json=body)
        assert r.status_code == 400
        assert not r.get_json()['Success']

    def test_measurement_stream_invalid_pagination_returns_400(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        r_dev = client.post('/api/deviceRegistry/createManualDevice', json={'Name': 'Paginate'}, headers=_auth_header(token))
        bid = r_dev.get_json()['Data']['BusinessDeviceId']

        r = client.get(f'/api/measurement/stream/{bid}?limit=x&offset=y', headers=_auth_header(token))
        assert r.status_code == 400
