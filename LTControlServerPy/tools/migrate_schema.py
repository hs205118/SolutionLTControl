import os
import sys


def main() -> int:
    project_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
    if project_dir not in sys.path:
        sys.path.insert(0, project_dir)

    from app import _migrate_schema, create_app
    from extensions import db

    app = create_app()
    with app.app_context():
        import models  # noqa: F401 - ensure all models are registered before create_all

        db.create_all()
        _migrate_schema(app, strict=True)

    print('Schema migration completed')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
