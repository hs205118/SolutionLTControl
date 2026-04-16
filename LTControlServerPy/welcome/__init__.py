from datetime import datetime
from flask import Blueprint, render_template, request

welcome_bp = Blueprint('welcome', __name__, template_folder='../templates')


@welcome_bp.route('/')
def index():
    return render_template('welcome_index.html', current_year=datetime.now().year)


@welcome_bp.route('/Welcome/Guide')
def guide():
    return render_template('welcome_guide.html', current_year=datetime.now().year)


@welcome_bp.route('/Welcome/Privacy')
def privacy():
    return render_template('welcome_privacy.html', current_year=datetime.now().year)
