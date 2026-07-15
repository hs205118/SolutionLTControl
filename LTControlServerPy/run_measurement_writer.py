"""Dedicated durable measurement writer service.

Web and TCP ingress processes place ordered jobs on partitioned Redis Streams.
This process is the only production owner of SessionSqliteWriter objects.
"""
from __future__ import annotations

import os
import signal

os.environ.setdefault('PROCESS_ROLE', 'writer')
os.environ.setdefault('START_EMBEDDED_TCP_SERVICES', 'false')

from app import create_app
from storage.distributed_write_queue import PartitionedWriteWorker, WriteJob
from storage.sqlite_session_store import get_session_data_store


app = create_app()


def handle_job(job: WriteJob) -> dict:
    store = get_session_data_store()
    payload = job.payload
    if job.operation == 'initialize':
        writer = store._ensure_session_local(job.session_id, payload.get('meta') or {})
        return {'initialized': True, 'file_path': str(writer.active_path)}
    if job.operation == 'append':
        return store._append_batch_local(
            job.session_id,
            payload['batch'],
            payload.get('meta') or {},
        )
    if job.operation == 'seal':
        return store._seal_report_local(
            job.session_id,
            int(payload['report_version']),
            int(payload['completed_at_ms']),
            payload.get('final_meta') or {},
        )
    if job.operation == 'discard':
        store._discard_local(job.session_id)
        return {'discarded': True}
    raise ValueError(f'unsupported measurement write operation: {job.operation}')


if __name__ == '__main__':
    worker = PartitionedWriteWorker(app, handle_job)

    def stop_worker(_signum, _frame):
        worker.stop()

    signal.signal(signal.SIGTERM, stop_worker)
    signal.signal(signal.SIGINT, stop_worker)
    worker.run()

