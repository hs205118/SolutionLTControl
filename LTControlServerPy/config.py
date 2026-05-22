import os
from urllib.parse import quote_plus
from dotenv import load_dotenv

load_dotenv()


class Config:
    # 2026-04-16: Add software version info for admin dashboard display
    APP_NAME = 'Meter Helper'
    APP_VERSION = '1.0.0'
    APP_BUILD_DATE = '2026-04-16'

    SECRET_KEY = os.getenv('SECRET_KEY', 'change-me')
    JWT_SECRET_KEY = os.getenv('JWT_SECRET_KEY', 'change-me')
    JWT_ISSUER = os.getenv('JWT_ISSUER', 'LTControlServer')
    JWT_AUDIENCE = os.getenv('JWT_AUDIENCE', 'LTControlServerUsers')
    JWT_EXPIRY_MINUTES = int(os.getenv('JWT_EXPIRY_MINUTES', '60'))
    RELAY_SHARED_SECRET = os.getenv('RELAY_SHARED_SECRET', 'replace-this-relay-secret')
    DASHBOARD_BASE_URL = os.getenv('DASHBOARD_BASE_URL', '/api/dashboard/board')

    DB_HOST = os.getenv('DB_HOST', '127.0.0.1')
    DB_PORT = int(os.getenv('DB_PORT', '3306'))
    DB_USER = os.getenv('DB_USER', 'root')
    DB_PASSWORD = os.getenv('DB_PASSWORD', 'root')
    DB_NAME = os.getenv('DB_NAME', 'ltcontrol')

    SQLALCHEMY_DATABASE_URI = (
        f"mysql+pymysql://{DB_USER}:{quote_plus(DB_PASSWORD)}@{DB_HOST}:{DB_PORT}/{DB_NAME}"
        "?charset=utf8mb4"
    )
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    SQLALCHEMY_ECHO = False

    BASE_DIR = os.path.abspath(os.path.dirname(__file__))
    UPLOAD_DIR = os.path.join(BASE_DIR, os.getenv('UPLOAD_DIR', 'uploads'))
    ERROR_LOG_DIR = os.path.join(BASE_DIR, os.getenv('ERROR_LOG_DIR', 'error_logs'))

    MAX_CONTENT_LENGTH = 100 * 1024 * 1024  # 100MB

    # SMTP
    SMTP_SERVER = os.getenv('SMTP_SERVER', 'smtp.qq.com')
    SMTP_PORT = int(os.getenv('SMTP_PORT', '465'))
    SMTP_USE_SSL = os.getenv('SMTP_USE_SSL', 'true').lower() == 'true'
    SMTP_USERNAME = os.getenv('SMTP_USERNAME', '')
    SMTP_PASSWORD = os.getenv('SMTP_PASSWORD', '')
    SMTP_FROM_NAME = os.getenv('SMTP_FROM_NAME', 'Meter Helper')
