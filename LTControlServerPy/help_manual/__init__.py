"""Role-aware routes for the static MeterHelper user manuals."""

from pathlib import Path

from flask import Blueprint, abort, make_response, redirect, request, send_from_directory, url_for
from flask_login import current_user


help_bp = Blueprint('help_manual', __name__)

_MANUAL_ROOT = Path(__file__).resolve().parent.parent / 'meterhelper-manual'
_USER_GUIDES = {
    'zh': _MANUAL_ROOT / 'user-guide',
    'en': _MANUAL_ROOT / 'user-guide-en',
}


def _normalize_language(value):
    language = (value or '').strip().lower().replace('-', '_')
    return 'en' if language.startswith('en') else 'zh'


def _requested_user_language():
    explicit = request.args.get('lang')
    if explicit:
        return _normalize_language(explicit)
    saved = request.cookies.get('help_language')
    if saved:
        return _normalize_language(saved)
    best = request.accept_languages.best_match(('zh-CN', 'en'))
    return _normalize_language(best)


def _send_manual_file(root, file_path):
    relative_path = (file_path or '').strip('/') or 'index.html'
    if relative_path.endswith('/'):
        relative_path += 'index.html'
    return send_from_directory(root, relative_path)


@help_bp.route('/help')
@help_bp.route('/help/')
@help_bp.route('/help/index.html')
def help_home():
    """Send each signed-in web user to the manual allowed for that role."""
    if current_user.is_authenticated and current_user.is_admin:
        return redirect(url_for('help_manual.admin_manual'))
    return redirect(url_for('help_manual.user_manual', lang=_requested_user_language()))


@help_bp.route('/help/assets/<path:file_path>')
@help_bp.route('/help/user/assets/<path:file_path>')
@help_bp.route('/help/admin/assets/<path:file_path>')
def manual_asset(file_path):
    return _send_manual_file(_MANUAL_ROOT / 'assets', file_path)


@help_bp.route('/help/user/')
@help_bp.route('/help/user/<path:file_path>')
def user_manual(file_path='index.html'):
    """Public user manual used by both the web UI and mobile/desktop clients."""
    language = _requested_user_language()
    guide_root = _USER_GUIDES[language]
    if not guide_root.is_dir():
        guide_root = _USER_GUIDES['zh']
        language = 'zh'
    response = make_response(_send_manual_file(guide_root, file_path))
    response.set_cookie(
        'help_language', language, max_age=31536000, samesite='Lax', httponly=True,
    )
    return response


@help_bp.route('/help/admin/')
@help_bp.route('/help/admin/<path:file_path>')
def admin_manual(file_path='index.html'):
    """Administrator manual is web-only and never exposed to normal users."""
    if not current_user.is_authenticated:
        return redirect(url_for('admin.login', next=request.url))
    if not current_user.is_admin:
        abort(404)
    return _send_manual_file(_MANUAL_ROOT / 'admin-guide', file_path)


def register_help_blueprint(app):
    app.register_blueprint(help_bp)
