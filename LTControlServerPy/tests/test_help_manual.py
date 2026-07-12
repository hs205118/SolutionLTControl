import pytest

from tests.conftest import make_user_code, register_and_login


USER_CHAPTERS = (
    'ch01-register-login',
    'ch02-device-connect-scan',
    'ch03-realtime-monitor',
    'ch04-inspection',
    'ch05-report-export',
    'ch06-data-sync',
    'ch07-membership-activation',
    'ch08-monitor-board-app',
    'ch09-profile-settings',
    'ch10-device-sharing',
    'ch11-faq',
)


def _login_admin(client):
    response = client.post(
        '/login',
        data={'login_name': 'admin', 'password': 'admin123'},
        follow_redirects=False,
    )
    assert response.status_code in (302, 303)


def test_user_manual_is_public_and_language_aware(client):
    zh = client.get('/help/user/?lang=zh_CN')
    assert zh.status_code == 200
    assert '普通用户手册' in zh.get_data(as_text=True)
    assert zh.headers.get('Set-Cookie')

    en = client.get('/help/user/?lang=en_US')
    assert en.status_code == 200
    assert 'MeterHelper User Manual' in en.get_data(as_text=True)

    # Relative chapter navigation keeps using the selected language cookie.
    chapter = client.get('/help/user/ch01-register-login/index.html')
    assert chapter.status_code == 200
    assert 'Registration and sign-in' in chapter.get_data(as_text=True)


def test_manual_shared_assets_are_available(client):
    response = client.get('/help/assets/css/style.css')
    assert response.status_code == 200
    assert response.mimetype == 'text/css'


@pytest.mark.parametrize('language', ('zh_CN', 'en_US'))
@pytest.mark.parametrize('chapter', USER_CHAPTERS)
def test_every_user_manual_chapter_is_available(client, language, chapter):
    client.get(f'/help/user/?lang={language}')
    response = client.get(f'/help/user/{chapter}/index.html')
    assert response.status_code == 200
    assert response.mimetype == 'text/html'


def test_anonymous_user_cannot_open_admin_manual(client):
    response = client.get('/help/admin/', follow_redirects=False)
    assert response.status_code in (302, 303)
    assert '/login' in response.headers['Location']


def test_normal_web_user_sees_only_user_manual(client):
    user_code = make_user_code('manual')
    password = 'TestPass1234!'
    register_and_login(client, user_code=user_code, pwd=password)

    login = client.post(
        '/login',
        data={'login_name': user_code, 'password': password},
        follow_redirects=False,
    )
    assert login.status_code in (302, 303)

    home = client.get('/help', follow_redirects=False)
    assert home.status_code in (302, 303)
    assert '/help/user/' in home.headers['Location']
    assert client.get('/help/admin/').status_code == 404


def test_admin_web_user_gets_chinese_admin_manual(client):
    _login_admin(client)
    home = client.get('/help', follow_redirects=False)
    assert home.status_code in (302, 303)
    assert '/help/admin/' in home.headers['Location']

    manual = client.get('/help/admin/')
    assert manual.status_code == 200
    assert '管理员手册' in manual.get_data(as_text=True)

    chapter = client.get('/help/admin/ch01-login-security/index.html')
    assert chapter.status_code == 200
    assert '登录与账号安全' in chapter.get_data(as_text=True)

    dashboard = client.get('/admin')
    assert '帮助文档' in dashboard.get_data(as_text=True)
