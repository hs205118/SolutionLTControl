import os

from app import create_app

app = create_app()

if __name__ == '__main__':
    if os.getenv('LTCONTROL_ALLOW_DEVELOPMENT_SERVER', '').lower() != 'true':
        raise SystemExit(
            'Refusing to start the development server. Use gunicorn run:app in '
            'production, or run_dev.py for local development. Set '
            'LTCONTROL_ALLOW_DEVELOPMENT_SERVER=true only when this is intentional.'
        )
    app.run(host='0.0.0.0', port=6688, debug=True)
