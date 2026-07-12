import html
import json
import re
from pathlib import Path

from flask import request, session


SUPPORTED_LANGUAGES = ('en', 'zh')
DEFAULT_LANGUAGE = 'en'

MESSAGES = {
    'auth.credentials_required': {'en': 'Username and password are required.', 'zh': '用户名和密码不能为空。'},
    'auth.user_not_found': {'en': 'User does not exist.', 'zh': '用户不存在。'},
    'auth.user_disabled': {'en': 'User has been disabled.', 'zh': '用户已被禁用。'},
    'auth.user_not_activated': {'en': 'User is not activated.', 'zh': '用户未激活。'},
    'auth.password_incorrect': {'en': 'Incorrect password.', 'zh': '密码错误。'},
    'auth.login_success': {'en': 'Login successful.', 'zh': '登录成功。'},
    'auth.register_required': {'en': 'Username, name, and password are required.', 'zh': '用户名、姓名和密码都必须填写。'},
    'auth.username_exists': {'en': 'Username already exists.', 'zh': '用户名已存在。'},
    'auth.email_exists': {'en': 'This email is already registered.', 'zh': '该邮箱已被注册。'},
    'auth.register_success': {'en': 'Registration successful.', 'zh': '注册成功。'},
    'auth.email_required': {'en': 'Email address is required.', 'zh': '请输入邮箱地址。'},
    'auth.email_not_registered': {'en': 'This email is not registered.', 'zh': '该邮箱未注册。'},
    'auth.retry_later': {'en': 'Please try again in {seconds} seconds.', 'zh': '请 {seconds} 秒后再试。'},
    'auth.email_send_failed': {'en': 'Failed to send email: {error}', 'zh': '发送邮件失败: {error}'},
    'auth.verification_sent': {'en': 'Verification code has been sent to your email.', 'zh': '验证码已发送到您的邮箱。'},
    'auth.all_fields_required': {'en': 'All fields are required.', 'zh': '所有字段都必须填写。'},
    'auth.password_too_short': {'en': 'Password must be at least 6 characters.', 'zh': '密码长度不能少于6位。'},
    'auth.verification_invalid': {'en': 'Invalid verification code.', 'zh': '验证码无效。'},
    'auth.verification_expired': {'en': 'Verification code has expired. Please request a new one.', 'zh': '验证码已过期，请重新获取。'},
    'auth.password_reset_success': {'en': 'Password reset successful. Please log in with your new password.', 'zh': '密码重置成功，请使用新密码登录。'},
    'device.activation.expired': {
        'en': 'Device activation has expired. Please renew the device activation on the server.',
        'zh': '设备激活已过期，请前往服务器续费激活。',
    },
    'device.activation.required': {
        'en': 'Device is not activated. Please activate the device on the server.',
        'zh': '设备尚未激活，请前往服务器激活设备。',
    },
    'device.rate_limited': {
        'en': 'Upload too frequent. Data was not saved. Please retry after {retry_ms} ms.',
        'zh': '上传过于频繁，数据未存储，请等待 {retry_ms} 毫秒后重试。',
    },
    'device.already_bound': {
        'en': 'This device is already bound to account [{account}]. Each device can only be bound to one account. Please contact the administrator.',
        'zh': '该设备已被账户 [{account}] 绑定，每台设备只能绑定一个账户，请联系管理员。',
    },
    'device.local_id_already_synced': {
        'en': 'This local device ID has already been synced by another account and cannot be bound again.',
        'zh': '该本地设备ID已被其他账户同步，不可重复绑定。',
    },
}

UI_MESSAGES = {
    'site.admin_title': {'en': 'Meter Helper Admin', 'zh': 'Meter Helper 管理后台'},
    'auth.user_login': {'en': 'Meter Helper Sign In', 'zh': 'Meter Helper 用户登录'},
    'auth.account_or_email': {'en': 'Account or Email', 'zh': '账号或邮箱'},
    'auth.password': {'en': 'Password', 'zh': '密码'},
    'auth.sign_in': {'en': 'Sign In', 'zh': '登 录'},
    'auth.forgot_password': {'en': 'Forgot Password?', 'zh': '忘记密码？'},
    'auth.login_required': {'en': 'Please sign in first.', 'zh': '请先登录'},
    'auth.admin_required': {'en': 'Administrator access is required.', 'zh': '无管理员权限'},
    'auth.login_rate_limited': {'en': 'Too many failed attempts. Try again in {seconds} seconds.', 'zh': '登录失败次数过多，请 {seconds} 秒后再试'},
    'auth.credentials_required': {'en': 'Username and password are required.', 'zh': '请输入用户名和密码'},
    'auth.user_not_found': {'en': 'User does not exist.', 'zh': '用户不存在'},
    'auth.user_disabled': {'en': 'User has been disabled.', 'zh': '用户已被禁用'},
    'auth.password_incorrect': {'en': 'Incorrect password.', 'zh': '密码错误'},
    'auth.platform_subtitle': {'en': 'Device Data Management Platform', 'zh': '设备数据管理平台'},
    'auth.login_account': {'en': 'Sign in to your account', 'zh': '登录账号'},
    'auth.username_or_email': {'en': 'Username / Email', 'zh': '用户名 / 邮箱'},
    'auth.username_or_email_placeholder': {'en': 'Enter username or email', 'zh': '请输入用户名或邮箱'},
    'auth.password_placeholder': {'en': 'Enter password', 'zh': '请输入密码'},
    'auth.demo_account': {'en': 'Demo account: admin / admin123', 'zh': '演示账号：admin / admin123'},
    'auth.fill_credentials': {'en': 'Enter username and password.', 'zh': '请填写用户名和密码'},
    'auth.signing_in': {'en': 'Signing in…', 'zh': '登录中…'},
    'auth.login_redirecting': {'en': 'Signed in. Redirecting…', 'zh': '登录成功，跳转中…'},
    'auth.login_failed': {'en': 'Sign-in failed.', 'zh': '登录失败'},
    'common.network_retry': {'en': 'Network error. Please retry.', 'zh': '网络错误，请重试'},
    'language.chinese': {'en': 'Chinese', 'zh': '中文'},
    'language.english': {'en': 'English', 'zh': 'English'},
    'nav.overview': {'en': 'Overview', 'zh': '总览'},
    'nav.devices': {'en': 'Devices', 'zh': '设备'},
    'nav.activate': {'en': 'Activate', 'zh': '激活'},
    'nav.plans': {'en': 'Plans', 'zh': '套餐'},
    'nav.help': {'en': 'Help', 'zh': '帮助文档'},
}


def resolve_language(default=DEFAULT_LANGUAGE):
    value = (
        request.args.get('lang')
        or request.headers.get('X-Language')
        or request.headers.get('X-Lang')
        or session.get('language', '')
        or request.cookies.get('language', '')
        or ''
    ).strip().lower()
    if value.startswith('zh'):
        return 'zh'
    if value.startswith('en'):
        return 'en'

    best = request.accept_languages.best_match(SUPPORTED_LANGUAGES)
    if best:
        return best
    return default if default in SUPPORTED_LANGUAGES else DEFAULT_LANGUAGE


def message(key, lang=None, default=None, **kwargs):
    lang = lang or resolve_language()
    template = MESSAGES.get(key, {}).get(lang) or MESSAGES.get(key, {}).get(DEFAULT_LANGUAGE) or default or key
    return template.format(**kwargs) if kwargs else template


def device_message(key, **kwargs):
    return message(key, lang='en', **kwargs)


def ui_message(key, lang=None, default=None, **kwargs):
    """Translate server-rendered UI text without embedding language literals in templates."""
    lang = lang or resolve_language(default='zh')
    template = (
        UI_MESSAGES.get(key, {}).get(lang)
        or UI_MESSAGES.get(key, {}).get('zh')
        or default
        or key
    )
    return template.format(**kwargs) if kwargs else template


def _load_phrase_translations():
    """Build a compatibility catalog for legacy templates while they migrate to keys."""
    phrases = {
        values['zh']: values['en']
        for values in UI_MESSAGES.values()
        if values.get('zh') and values.get('en')
    }
    project_root = Path(__file__).resolve().parent.parent
    mobile_languages = project_root / 'solutionltcontrol' / 'assets' / 'languages'
    try:
        zh = json.loads((mobile_languages / 'zh_CN.json').read_text(encoding='utf-8'))
        en = json.loads((mobile_languages / 'en_US.json').read_text(encoding='utf-8'))
        for key, zh_text in zh.items():
            en_text = en.get(key)
            if isinstance(zh_text, str) and isinstance(en_text, str) and zh_text != en_text:
                phrases.setdefault(zh_text, en_text)
    except (OSError, ValueError):
        pass

    attribute_pattern = re.compile(
        r'data-zh=(?P<quote>["\'])(?P<zh>.*?)(?P=quote)\s+'
        r'data-en=(?P<enquote>["\'])(?P<en>.*?)(?P=enquote)',
        re.DOTALL,
    )
    for template in (Path(__file__).resolve().parent / 'templates').glob('*.html'):
        try:
            source = template.read_text(encoding='utf-8')
        except OSError:
            continue
        for match in attribute_pattern.finditer(source):
            zh_text = html.unescape(match.group('zh')).strip()
            en_text = html.unescape(match.group('en')).strip()
            if zh_text and en_text:
                phrases.setdefault(zh_text, en_text)
    return tuple(sorted(phrases.items(), key=lambda item: len(item[0]), reverse=True))


PHRASE_TRANSLATIONS = _load_phrase_translations()


def translate_legacy_html(body, lang=None):
    """Translate text in legacy HTML/JavaScript using the shared phrase catalog."""
    if (lang or resolve_language(default='zh')) != 'en':
        return body
    for zh_text, en_text in PHRASE_TRANSLATIONS:
        body = body.replace(zh_text, en_text)
    return body
