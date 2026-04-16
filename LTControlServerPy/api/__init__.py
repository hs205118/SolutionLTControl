from .auth import auth_bp
from .data_sync import data_sync_bp
from .languages import languages_bp
from .setting_config import setting_config_bp
from .privacy import privacy_bp
from .verify_server import verify_bp
from .error_log import error_log_bp
from .user_api import user_api_bp


def register_api_blueprints(app):
    app.register_blueprint(auth_bp, url_prefix='/api/auth')
    app.register_blueprint(data_sync_bp, url_prefix='/api/dataSync')
    app.register_blueprint(languages_bp, url_prefix='/api/languages')
    app.register_blueprint(setting_config_bp, url_prefix='/api/settingConfig')
    app.register_blueprint(privacy_bp, url_prefix='/api/privacy')
    app.register_blueprint(verify_bp, url_prefix='/api/verifyServer')
    app.register_blueprint(error_log_bp, url_prefix='/api/errorLog')
    app.register_blueprint(user_api_bp, url_prefix='/api/user')
