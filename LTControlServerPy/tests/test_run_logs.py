# 修改时间：2026-06-12  修改原因：覆盖运行日志后台菜单接口，确保仅管理员可访问
import os
import time

from tests.conftest import register_and_login


def _login_admin(client):
    admin_login = client.post('/login', data={'login_name': 'admin', 'password': 'admin123'})
    assert admin_login.status_code == 302


def _log_dir(app):
    return os.path.join(app.config['BASE_DIR'], 'logs')


def _write_run_log(app, file_name, content='pytest log'):
    path = os.path.join(_log_dir(app), file_name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(content)
    return path


def _cleanup_run_logs(app, file_names):
    for file_name in file_names:
        path = os.path.join(_log_dir(app), file_name)
        if os.path.exists(path):
            os.remove(path)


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
    _login_admin(client)

    allowed = client.get('/api/admin/run_logs')
    assert allowed.status_code == 200
    data = allowed.get_json()
    assert data['flag'] is True
    assert any(item['file_name'] == 'server.log' for item in data['data'])


def test_run_logs_api_supports_pagination(client, app):
    file_names = [f'server.log.pytest-page-{i}' for i in range(3)]
    try:
        for idx, file_name in enumerate(file_names):
            path = _write_run_log(app, file_name, f'page {idx}')
            os.utime(path, (time.time() + idx, time.time() + idx))

        _login_admin(client)
        resp = client.get('/api/admin/run_logs?page=1&per_page=2')
        assert resp.status_code == 200
        data = resp.get_json()
        assert data['flag'] is True
        assert data['page'] == 1
        assert data['per_page'] == 2
        assert data['total'] >= 3
        assert data['pages'] >= 2
        assert len(data['data']) == 2
    finally:
        _cleanup_run_logs(app, file_names)


def test_run_logs_api_delete_single_file(client, app):
    file_name = 'server.log.pytest-delete-one'
    path = _write_run_log(app, file_name, 'delete me')
    try:
        _login_admin(client)
        resp = client.post(f'/api/admin/run_logs/{file_name}/delete')
        assert resp.status_code == 200
        data = resp.get_json()
        assert data['flag'] is True
        assert data['deleted'] == [file_name]
        assert not os.path.exists(path)
    finally:
        _cleanup_run_logs(app, [file_name])


def test_run_logs_api_batch_delete_files(client, app):
    file_names = ['server.log.pytest-batch-1', 'server.log.pytest-batch-2']
    try:
        for file_name in file_names:
            _write_run_log(app, file_name, 'batch delete me')

        _login_admin(client)
        resp = client.post('/api/admin/run_logs/batch_delete', json={'file_names': file_names})
        assert resp.status_code == 200
        data = resp.get_json()
        assert data['flag'] is True
        assert sorted(data['deleted']) == sorted(file_names)
        assert data['failed'] == []
        for file_name in file_names:
            assert not os.path.exists(os.path.join(_log_dir(app), file_name))
    finally:
        _cleanup_run_logs(app, file_names)


def test_run_logs_api_delete_rejects_non_admin(client, app):
    file_name = 'server.log.pytest-denied'
    _write_run_log(app, file_name, 'keep me')
    try:
        pwd = 'TestPass1234!'
        with app.app_context():
            user_code, _ = register_and_login(client, pwd=pwd)

        login_resp = client.post('/login', data={'login_name': user_code, 'password': pwd})
        assert login_resp.status_code in (302, 200)

        resp = client.post(f'/api/admin/run_logs/{file_name}/delete')
        assert resp.status_code == 403
        data = resp.get_json()
        assert data['flag'] is False
        assert os.path.exists(os.path.join(_log_dir(app), file_name))
    finally:
        _cleanup_run_logs(app, [file_name])
