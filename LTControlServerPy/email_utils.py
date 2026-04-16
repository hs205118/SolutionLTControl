import smtplib
import random
import string
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from flask import current_app


def generate_verification_code(length=6):
    return ''.join(random.choices(string.digits, k=length))


def send_verification_email(to_email, code):
    cfg = current_app.config
    smtp_server = cfg.get('SMTP_SERVER')
    smtp_port = cfg.get('SMTP_PORT', 465)
    use_ssl = cfg.get('SMTP_USE_SSL', True)
    username = cfg.get('SMTP_USERNAME')
    password = cfg.get('SMTP_PASSWORD')
    from_name = cfg.get('SMTP_FROM_NAME', 'LTControl')

    if not username or not password:
        raise ValueError('SMTP not configured')

    subject = 'LTControl - Password Reset Verification Code'
    html = f"""
    <div style="max-width:480px;margin:0 auto;padding:24px;font-family:Arial,sans-serif;background:#f8f9fa;border-radius:8px;">
        <h2 style="color:#2c3e50;text-align:center;">LTControl Password Reset</h2>
        <p style="color:#555;">You are requesting a password reset. Your verification code is:</p>
        <div style="text-align:center;margin:24px 0;">
            <span style="font-size:32px;font-weight:bold;letter-spacing:8px;color:#4F46E5;background:#e8e7ff;padding:12px 24px;border-radius:8px;">{code}</span>
        </div>
        <p style="color:#555;">This code is valid for <strong>10 minutes</strong>. If you did not request this, please ignore this email.</p>
        <hr style="border:none;border-top:1px solid #ddd;margin:20px 0;">
        <p style="color:#999;font-size:12px;text-align:center;">&copy; LTControl System</p>
    </div>
    """

    msg = MIMEMultipart('alternative')
    msg['Subject'] = subject
    msg['From'] = f'{from_name} <{username}>'
    msg['To'] = to_email
    msg.attach(MIMEText(html, 'html', 'utf-8'))

    if use_ssl:
        server = smtplib.SMTP_SSL(smtp_server, smtp_port, timeout=15)
    else:
        server = smtplib.SMTP(smtp_server, smtp_port, timeout=15)
        server.starttls()

    server.login(username, password)
    server.sendmail(username, [to_email], msg.as_string())
    server.quit()
