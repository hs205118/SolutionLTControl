import os
from flask import Flask
from config import Config
from extensions import db, login_manager


def create_app():
    app = Flask(__name__, template_folder='templates', static_folder='static')
    app.config.from_object(Config)

    # Ensure dirs exist
    os.makedirs(app.config['UPLOAD_DIR'], exist_ok=True)
    os.makedirs(app.config['ERROR_LOG_DIR'], exist_ok=True)

    # Extensions
    db.init_app(app)
    login_manager.init_app(app)

    @login_manager.user_loader
    def load_user(user_id):
        from models.user import User
        return User.query.get(int(user_id))

    # Blueprints
    from api import register_api_blueprints
    from admin import register_admin_blueprint
    from welcome import welcome_bp
    register_api_blueprints(app)
    register_admin_blueprint(app)
    app.register_blueprint(welcome_bp)

    # Create tables
    with app.app_context():
        import models  # noqa - ensure all models loaded
        db.create_all()
        _seed_data()

    return app


def _seed_data():
    from models.user import User, Role, UserRole
    from utils import md5_hash

    if Role.query.count() == 0:
        admin_role = Role(name='管理员', description='系统管理员')
        user_role = Role(name='普通用户', description='普通用户')
        db.session.add(admin_role)
        db.session.add(user_role)
        db.session.commit()

    if User.query.count() == 0:
        admin = User(
            login_name='admin',
            real_name='管理员',
            email='admin@ltcontrol.com',
            password=md5_hash('admin123'),
            status=2,
        )
        db.session.add(admin)
        db.session.flush()

        db.session.add(UserRole(user_id=admin.id, role_id=1))
        db.session.commit()
