import os
import logging
from logging.handlers import RotatingFileHandler


def setup_logging(app):
    """Configure application-wide logging with file and console handlers."""
    log_dir = os.path.join(app.config['BASE_DIR'], 'logs')
    os.makedirs(log_dir, exist_ok=True)

    log_file = os.path.join(log_dir, 'server.log')
    formatter = logging.Formatter(
        '[%(asctime)s] %(levelname)s in %(module)s (%(funcName)s:%(lineno)d): %(message)s',
        datefmt='%Y-%m-%d %H:%M:%S'
    )

    # File handler: 10MB per file, keep 10 backups
    file_handler = RotatingFileHandler(log_file, maxBytes=10 * 1024 * 1024, backupCount=10, encoding='utf-8')
    file_handler.setFormatter(formatter)
    file_handler.setLevel(logging.DEBUG)

    # Console handler
    console_handler = logging.StreamHandler()
    console_handler.setFormatter(formatter)
    console_handler.setLevel(logging.INFO)

    # App logger
    app.logger.setLevel(logging.DEBUG)
    app.logger.addHandler(file_handler)
    app.logger.addHandler(console_handler)

    # 2026-04-16: Configure root logger so module-level loggers (api.data_sync, api.auth, etc.)
    # also write to the same log file. Without this, logger.info() in blueprints was silently lost.
    root_logger = logging.getLogger()
    root_logger.setLevel(logging.DEBUG)
    root_logger.addHandler(file_handler)
    root_logger.addHandler(console_handler)

    # Also capture werkzeug / sqlalchemy if needed
    logging.getLogger('werkzeug').setLevel(logging.INFO)

    app.logger.info('=== Meter Helper Server starting ===')
    app.logger.info(f'Log file: {log_file}')
    return log_file
