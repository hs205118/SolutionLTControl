import json
import os
import uuid

import pytest

from extensions import db
from models.config import Language, SettingConfig


@pytest.fixture()
def isolated_upload_dir(app, tmp_path):
    old_upload_dir = app.config['UPLOAD_DIR']
    app.config['UPLOAD_DIR'] = str(tmp_path)
    try:
        yield
    finally:
        app.config['UPLOAD_DIR'] = old_upload_dir


def _write_pack(app, file_name, payload):
    os.makedirs(app.config['UPLOAD_DIR'], exist_ok=True)
    path = os.path.join(app.config['UPLOAD_DIR'], file_name)
    with open(path, 'w', encoding='utf-8') as fp:
        json.dump(payload, fp)


def _admin_token(client):
    resp = client.post('/api/auth/login', json={
        'UserCode': 'admin',
        'UserPwd': 'admin123',
    })
    data = resp.get_json() or {}
    assert resp.status_code == 200 and data.get('Success'), data
    return data['Token']


def _admin_session(client):
    resp = client.post('/login', data={
        'login_name': 'admin',
        'password': 'admin123',
    })
    assert resp.status_code in (200, 302)


def test_language_pack_requires_publish_for_normal_users(client, app, isolated_upload_dir):
    code = f'test_lang_{uuid.uuid4().hex[:8]}'
    file_name = f'{uuid.uuid4().hex}.json'
    payload = {
        'VerifyTag': 'Language',
        'Code': code,
        'Name': 'Test Language',
        'Version': '9.9.9',
        'hello': 'world',
    }
    _write_pack(app, file_name, payload)

    with app.app_context():
        lang = Language(
            code=code,
            name='Test Language',
            version='9.9.9',
            file_md5='test',
            file_name='language.json',
            file_path=file_name,
            is_published=False,
        )
        db.session.add(lang)
        db.session.commit()
        uid = lang.uid

    public_list = client.get('/api/languages/getLanguages').get_json()
    assert code not in [item['Code'] for item in public_list['data']]
    assert client.get(f'/api/languages/download/{uid}').status_code == 404

    admin_token = _admin_token(client)
    admin_headers = {'Authorization': f'Bearer {admin_token}'}
    admin_list = client.get('/api/languages/getLanguages', headers=admin_headers).get_json()
    assert code in [item['Code'] for item in admin_list['data']]
    assert client.get(f'/api/languages/download/{uid}', headers=admin_headers).status_code == 200

    _admin_session(client)
    publish_resp = client.post(f'/api/admin/languages/publish/{uid}')
    assert publish_resp.status_code == 200
    assert (publish_resp.get_json() or {}).get('flag') is True

    public_list = client.get('/api/languages/getLanguages').get_json()
    assert code in [item['Code'] for item in public_list['data']]
    assert client.get(f'/api/languages/download/{uid}').status_code == 200


def test_config_pack_requires_publish_for_normal_users(client, app, isolated_upload_dir):
    code = f'test_cfg_{uuid.uuid4().hex[:8]}'
    file_name = f'{uuid.uuid4().hex}.json'
    payload = {
        'VerifyTag': 'LTConfig',
        'Code': code,
        'Name': 'Test Config',
        'Version': '9.9.9',
        'Devices': [],
    }
    _write_pack(app, file_name, payload)

    with app.app_context():
        cfg = SettingConfig(
            code=code,
            name='Test Config',
            version='9.9.9',
            file_md5='test',
            file_name='config.json',
            file_path=file_name,
            is_published=False,
        )
        db.session.add(cfg)
        db.session.commit()
        uid = cfg.uid

    public_list = client.get('/api/settingConfig/getConfigs').get_json()
    assert code not in [item['Code'] for item in public_list['data']]
    assert client.get(f'/api/settingConfig/download/{uid}').status_code == 404

    admin_token = _admin_token(client)
    admin_headers = {'Authorization': f'Bearer {admin_token}'}
    admin_list = client.get('/api/settingConfig/getConfigs', headers=admin_headers).get_json()
    assert code in [item['Code'] for item in admin_list['data']]
    assert client.get(f'/api/settingConfig/download/{uid}', headers=admin_headers).status_code == 200

    _admin_session(client)
    publish_resp = client.post(f'/api/admin/configs/publish/{uid}')
    assert publish_resp.status_code == 200
    assert (publish_resp.get_json() or {}).get('flag') is True

    public_list = client.get('/api/settingConfig/getConfigs').get_json()
    assert code in [item['Code'] for item in public_list['data']]
    assert client.get(f'/api/settingConfig/download/{uid}').status_code == 200
