from flask import request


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


def resolve_language(default=DEFAULT_LANGUAGE):
    value = (
        request.args.get('lang')
        or request.headers.get('X-Language')
        or request.headers.get('X-Lang')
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
