from __future__ import annotations

from models.measurement import MonitorMeasurementSession

from .sqlite_session_store import get_session_data_store


def recover_active_session_writers(app) -> dict:
    """Reopen valid RUNNING/COMPLETING SQLite files after a server restart."""
    store = get_session_data_store()
    recovered = 0
    missing = 0
    corrupt = 0
    sessions = MonitorMeasurementSession.query.filter(
        MonitorMeasurementSession.status.in_(('running', 'paused', 'ended')),
        MonitorMeasurementSession.is_deleted == False,
    ).all()
    for session in sessions:
        if not store.active_path(session.id).exists():
            missing += 1
            continue
        if not store.quick_check(session.id):
            corrupt += 1
            app.logger.error('Active report quick_check failed session_id=%s', session.id)
            continue
        store.ensure_session(session.id, {'session_id': session.id, 'status': 'RUNNING'})
        recovered += 1
    if sessions:
        app.logger.info(
            'Measurement SQLite recovery scanned=%s recovered=%s missing=%s corrupt=%s',
            len(sessions), recovered, missing, corrupt,
        )
    return {'scanned': len(sessions), 'recovered': recovered, 'missing': missing, 'corrupt': corrupt}
