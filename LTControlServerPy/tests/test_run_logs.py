# 修改时间：2026-06-12  修改原因：覆盖运行日志后台菜单接口，确保仅管理员可访问
from tests.conftest import register_and_login


def test_run_logs_api_admin_only(client, app):
    pwd = 'TestPass1234!'
    with app.app_context():
        user_code, _ = register_and_login(client, pwd=pwd)

    login_resp = client.post('/login', data={'login_name': user_code, 'password': pwd})
    assert login_resp.status_code in (302, 200)

    denied = client.get('/api/admin/run_logs')
    assert denied.status_code == 403
    denied_data = denied.get_json()
    assert denied_data['flag'] is False

    client.get('/logout')
    admin_login = client.post('/login', data={'login_name': 'admin', 'password': 'admin123'})
    assert admin_login.status_code == 302

    allowed = client.get('/api/admin/run_logs')
    assert allowed.status_code == 200
    data = allowed.get_json()
    assert data['flag'] is True
    assert any(item['file_name'] == 'server.log' for item in data['data'])
