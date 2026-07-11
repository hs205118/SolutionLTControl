from i18n import translate_legacy_html, ui_message
from flask import render_template


def test_ui_message_uses_requested_language(app):
    with app.test_request_context('/?lang=en'):
        assert ui_message('auth.sign_in') == 'Sign In'
    with app.test_request_context('/?lang=zh'):
        assert ui_message('auth.sign_in') == '登 录'


def test_admin_login_page_renders_from_translation_catalog(client):
    response = client.get('/login?lang=en')
    assert response.status_code == 200
    body = response.get_data(as_text=True)
    assert 'Meter Helper Sign In' in body
    assert 'Account or Email' in body
    assert '用户登录' not in body


def test_dashboard_login_javascript_is_localized(app):
    with app.test_request_context('/?lang=en'):
        body = render_template('dashboard_login.html')
    assert 'Device Data Management Platform' in body
    assert 'Network error. Please retry.' in body
    assert '网络错误' not in body


def test_legacy_html_uses_shared_mobile_and_template_phrases(app):
    with app.test_request_context('/?lang=en'):
        translated = translate_legacy_html('<p>确认</p><p>用户管理</p>')
    assert translated == '<p>Confirm</p><p>Users</p>'
