import redis
from flask import Blueprint, current_app, jsonify

from storage.distributed_write_queue import DistributedWriteQueue

verify_bp = Blueprint('verify_server', __name__)


@verify_bp.route('/verify', methods=['GET'])
def verify():
    return jsonify(success=True, message='VerifyPass')


@verify_bp.route('/concurrency', methods=['GET'])
def concurrency_health():
    """Shallow readiness check for load balancers and deployment scripts."""
    mode = current_app.config.get('MEASUREMENT_WRITE_MODE', 'sync')
    payload = {
        'Success': True,
        'Mode': mode,
        'ProcessRole': current_app.config.get('PROCESS_ROLE', 'web'),
    }
    if mode != 'redis_stream':
        payload['Message'] = 'synchronous local writer mode'
        return jsonify(payload)
    try:
        queue = DistributedWriteQueue()
        pipe = queue.client.pipeline(transaction=False)
        for partition in range(queue.partitions):
            pipe.get(queue.heartbeat_key(partition))
            pipe.get(queue.depth_key(partition))
            pipe.get(queue.depth_bytes_key(partition))
        rows = pipe.execute()
        heartbeats = rows[0::3]
        depths = [max(0, int(value or 0)) for value in rows[1::3]]
        depth_bytes = [max(0, int(value or 0)) for value in rows[2::3]]
        missing = [index for index, value in enumerate(heartbeats) if not value]
        payload.update({
            'Redis': 'ok',
            'Partitions': queue.partitions,
            'MissingWriterPartitions': missing,
            'QueueDepthTotal': sum(depths),
            'QueueDepthMax': max(depths or [0]),
            'QueueBytesTotal': sum(depth_bytes),
            'QueueBytesMax': max(depth_bytes or [0]),
            'QueueCapacityPerPartition': queue.max_pending,
            'QueueByteCapacityPerPartition': queue.max_pending_bytes,
        })
        if missing:
            payload['Success'] = False
            payload['Message'] = 'one or more writer partitions have no heartbeat'
            return jsonify(payload), 503
        payload['Message'] = 'distributed concurrency topology is ready'
        return jsonify(payload)
    except (redis.RedisError, RuntimeError) as exc:
        current_app.logger.warning('Concurrency readiness failed: %s', exc)
        payload.update(Success=False, Redis='unavailable', Message='distributed writer unavailable')
        return jsonify(payload), 503
