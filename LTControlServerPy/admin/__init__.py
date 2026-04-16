from .views import admin_bp


def register_admin_blueprint(app):
    app.register_blueprint(admin_bp)
