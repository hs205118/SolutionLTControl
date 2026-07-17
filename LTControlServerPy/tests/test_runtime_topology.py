# 时间：2026-07-16 详细注释：新增生产并发拓扑自检回归测试；覆盖多 worker
# 误用 sync、未启用 Redis 协调、重复启动 TCP 以及合法分布式配置，防止部署脚本回归。
import pytest

from config import validate_runtime_topology


def _config(**overrides):
    values = {
        'PROCESS_ROLE': 'web',
        'MEASUREMENT_WRITE_MODE': 'redis_stream',
        'DISTRIBUTED_COORDINATION_REQUIRED': True,
        'START_EMBEDDED_TCP_SERVICES': False,
    }
    values.update(overrides)
    return values


@pytest.mark.parametrize(
    ('overrides', 'expected'),
    [
        ({'MEASUREMENT_WRITE_MODE': 'sync'}, 'MEASUREMENT_WRITE_MODE=redis_stream'),
        ({'DISTRIBUTED_COORDINATION_REQUIRED': False}, 'DISTRIBUTED_COORDINATION_REQUIRED=true'),
        ({'START_EMBEDDED_TCP_SERVICES': True}, 'START_EMBEDDED_TCP_SERVICES=false'),
    ],
)
def test_multi_worker_web_rejects_unsafe_topology(overrides, expected):
    with pytest.raises(RuntimeError, match=expected):
        validate_runtime_topology(
            _config(**overrides),
            {'FLASK_ENV': 'production', 'WEB_CONCURRENCY': '4'},
        )


def test_multi_worker_web_accepts_distributed_topology():
    validate_runtime_topology(
        _config(),
        {'FLASK_ENV': 'production', 'WEB_CONCURRENCY': '4'},
    )


def test_local_development_does_not_require_distributed_topology():
    validate_runtime_topology(
        _config(
            MEASUREMENT_WRITE_MODE='sync',
            DISTRIBUTED_COORDINATION_REQUIRED=False,
            START_EMBEDDED_TCP_SERVICES=True,
        ),
        {'FLASK_ENV': 'development', 'WEB_CONCURRENCY': '4'},
    )
