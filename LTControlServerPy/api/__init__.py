from .auth import auth_bp
from .data_sync import data_sync_bp
from .languages import languages_bp
from .setting_config import setting_config_bp
from .privacy import privacy_bp
from .verify_server import verify_bp
from .error_log import error_log_bp
from .user_api import user_api_bp
from .device_registry import device_registry_bp
from .entitlement import entitlement_bp
from .billing import billing_bp
from .dashboard import dashboard_bp
from .relay_ingest import relay_ingest_bp
from .monitor_board import monitor_board_bp
from .measurement_v2 import measurement_v2_bp
# 修改时间：2026-05-30  修改原因：注册会员系统 API 蓝图
from .membership import membership_bp
# 修改时间：2026-06-16  修改原因：注册程序调试→接收调试 API 蓝图
from .debug_receiver import debug_receiver_bp
from .user_profile_config import user_profile_config_bp


def register_api_blueprints(app):
    app.register_blueprint(auth_bp, url_prefix='/api/auth')
    app.register_blueprint(data_sync_bp, url_prefix='/api/dataSync')
    app.register_blueprint(languages_bp, url_prefix='/api/languages')
    app.register_blueprint(setting_config_bp, url_prefix='/api/settingConfig')
    app.register_blueprint(privacy_bp, url_prefix='/api/privacy')
    app.register_blueprint(verify_bp, url_prefix='/api/verifyServer')
    app.register_blueprint(error_log_bp, url_prefix='/api/errorLog')
    app.register_blueprint(user_api_bp, url_prefix='/api/user')
    app.register_blueprint(device_registry_bp, url_prefix='/api/deviceRegistry')
    app.register_blueprint(entitlement_bp, url_prefix='/api/entitlement')
    app.register_blueprint(billing_bp, url_prefix='/api/billing')
    app.register_blueprint(dashboard_bp, url_prefix='/api/dashboard')
    app.register_blueprint(relay_ingest_bp, url_prefix='/api/relayIngest')
    app.register_blueprint(monitor_board_bp, url_prefix='/api/monitorBoard')
    app.register_blueprint(measurement_v2_bp, url_prefix='/api/v2')
    app.register_blueprint(membership_bp, url_prefix='/api/membership')
    # 修改时间：2026-06-16  修改原因：注册接收调试 API，供硬件 DTU 上报数据
    app.register_blueprint(debug_receiver_bp, url_prefix='/api/debugReceiver')
    app.register_blueprint(user_profile_config_bp, url_prefix='/api/userProfileConfig')
