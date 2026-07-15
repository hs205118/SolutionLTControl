"""Standalone TCP relay listener for multi-worker web deployments."""
from __future__ import annotations

import os
import signal
import time

os.environ.setdefault('PROCESS_ROLE', 'tcp')
os.environ.setdefault('START_EMBEDDED_TCP_SERVICES', 'true')

from app import create_app


app = create_app()


if __name__ == '__main__':
    stopping = False

    def stop_worker(_signum, _frame):
        global stopping
        stopping = True

    signal.signal(signal.SIGTERM, stop_worker)
    signal.signal(signal.SIGINT, stop_worker)
    while not stopping:
        time.sleep(1)

