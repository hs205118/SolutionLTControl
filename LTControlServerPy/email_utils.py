import smtplib
import random
import string
import logging
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from email.header import Header
from email.utils import formataddr
from flask import current_app

logger = logging.getLogger(__name__)


def generate_verification_code(length=6):
    return ''.join(random.choices(string.digits, k=length))


def get_smtp_settings():
    """Read SMTP settings from DB (system_configs table), fallback to Flask config."""
    from models.config import SystemConfig
    settings = {}
    try:
        rows = SystemConfig.query.filter_by(category='email_settings').all()
        for r in rows:
            settings[r.key] = r.value
    except Exception:
        pass

    cfg = current_app.config
    return {
        'smtp_host': settings.get('smtp_host') or cfg.get('SMTP_SERVER', ''),
        'smtp_port': int(settings.get('smtp_port') or cfg.get('SMTP_PORT', 465)),
        'smtp_user': settings.get('smtp_user') or cfg.get('SMTP_USERNAME', ''),
        'smtp_password': settings.get('smtp_password') or cfg.get('SMTP_PASSWORD', ''),
        'sender_name': settings.get('sender_name') or cfg.get('SMTP_FROM_NAME', 'LTControl'),
        'use_ssl': (settings.get('use_ssl', '') or str(cfg.get('SMTP_USE_SSL', True))).lower() in ('true', '1', 'yes'),
        'enabled': settings.get('enabled', 'true').lower() in ('true', '1', 'yes'),
    }


def send_verification_email(to_email, code):
    s = get_smtp_settings()

    if not s['smtp_host'] or not s['smtp_user'] or not s['smtp_password']:
        raise ValueError('SMTP邮箱服务未配置，请在系统设置中配置SMTP信息')

    subject = 'LTControl - 密码找回验证码'
    html = f"""
    <div style="max-width:480px;margin:0 auto;padding:24px;font-family:Arial,sans-serif;background:#f8f9fa;border-radius:8px;">
        <h2 style="color:#2c3e50;text-align:center;">LTControl 密码找回</h2>
        <p style="color:#555;">您正在进行密码找回操作，您的验证码是：</p>
        <div style="text-align:center;margin:24px 0;">
            <span style="font-size:32px;font-weight:bold;letter-spacing:8px;color:#4F46E5;background:#e8e7ff;padding:12px 24px;border-radius:8px;">{code}</span>
        </div>
        <p style="color:#555;">验证码有效期为 <strong>10分钟</strong>，请尽快使用。如非本人操作，请忽略此邮件。</p>
        <hr style="border:none;border-top:1px solid #ddd;margin:20px 0;">
        <p style="color:#999;font-size:12px;text-align:center;">&copy; LTControl System</p>
    </div>
    """

    msg = MIMEMultipart('alternative')
    msg['Subject'] = Header(subject, 'utf-8')
    msg['From'] = formataddr((str(Header(s['sender_name'], 'utf-8')), s['smtp_user']))
    msg['To'] = to_email
    msg.attach(MIMEText(html, 'html', 'utf-8'))

    if s['use_ssl']:
        server = smtplib.SMTP_SSL(s['smtp_host'], s['smtp_port'], timeout=15)
    else:
        server = smtplib.SMTP(s['smtp_host'], s['smtp_port'], timeout=15)
        server.starttls()

    server.login(s['smtp_user'], s['smtp_password'])
    server.sendmail(s['smtp_user'], [to_email], msg.as_string())
    server.quit()
    logger.info(f'Verification email sent to [{to_email}]')


def send_test_email(to_email):
    """Send a test email to verify SMTP configuration."""
    s = get_smtp_settings()

    if not s['smtp_host'] or not s['smtp_user'] or not s['smtp_password']:
        raise ValueError('SMTP邮箱服务未配置')

    html = """
    <div style="max-width:480px;margin:0 auto;padding:24px;font-family:Arial,sans-serif;background:#f8f9fa;border-radius:8px;">
        <h2 style="color:#52c41a;text-align:center;">SMTP 配置测试成功</h2>
        <p style="color:#555;text-align:center;">如果您收到此邮件，说明SMTP邮箱配置正确。</p>
        <hr style="border:none;border-top:1px solid #ddd;margin:20px 0;">
        <p style="color:#999;font-size:12px;text-align:center;">&copy; LTControl System</p>
    </div>
    """

    msg = MIMEMultipart('alternative')
    msg['Subject'] = Header('LTControl - SMTP配置测试', 'utf-8')
    msg['From'] = formataddr((str(Header(s['sender_name'], 'utf-8')), s['smtp_user']))
    msg['To'] = to_email
    msg.attach(MIMEText(html, 'html', 'utf-8'))

    if s['use_ssl']:
        server = smtplib.SMTP_SSL(s['smtp_host'], s['smtp_port'], timeout=15)
    else:
        server = smtplib.SMTP(s['smtp_host'], s['smtp_port'], timeout=15)
        server.starttls()

    server.login(s['smtp_user'], s['smtp_password'])
    server.sendmail(s['smtp_user'], [to_email], msg.as_string())
    server.quit()
