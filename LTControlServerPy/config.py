import os
from urllib.parse import quote_plus
from dotenv import load_dotenv

load_dotenv()


def validate_runtime_topology(config, environ=None):
    """Reject production process layouts that can corrupt shared write state."""
    # 时间：2026-07-16 详细注释：将高并发部署约束从文档提升为启动时强制自检；
    # 影响生产 Web 进程启动，防止多 Gunicorn worker 误用本地 sync writer、进程内限流
    # 或重复启动 TCP 监听；本地开发和 pytest 不受影响。
    environment = environ or os.environ
    if str(environment.get('FLASK_ENV', 'production')).lower() != 'production':
        return

    role = str(config.get('PROCESS_ROLE', 'web')).lower()
    mode = str(config.get('MEASUREMENT_WRITE_MODE', 'sync')).lower()
    distributed_required = bool(config.get('DISTRIBUTED_COORDINATION_REQUIRED', False))
    embedded_tcp = bool(config.get('START_EMBEDDED_TCP_SERVICES', True))
    raw_worker_count = environment.get('WEB_CONCURRENCY', '1')
    try:
        worker_count = int(raw_worker_count)
    except (TypeError, ValueError) as exc:
        raise RuntimeError('WEB_CONCURRENCY must be a positive integer') from exc
    if worker_count < 1:
        raise RuntimeError('WEB_CONCURRENCY must be a positive integer')

    if mode == 'redis_stream' and not distributed_required:
        raise RuntimeError(
            'DISTRIBUTED_COORDINATION_REQUIRED=true is required when '
            'MEASUREMENT_WRITE_MODE=redis_stream in production'
        )

    if role == 'web' and worker_count > 1:
        violations = []
        if mode != 'redis_stream':
            violations.append('MEASUREMENT_WRITE_MODE=redis_stream')
        if not distributed_required:
            violations.append('DISTRIBUTED_COORDINATION_REQUIRED=true')
        if embedded_tcp:
            violations.append('START_EMBEDDED_TCP_SERVICES=false')
        if violations:
            raise RuntimeError(
                'Unsafe multi-worker production topology; required settings: '
                + ', '.join(violations)
            )


class Config:
    # 2026-04-16: Add software version info for admin dashboard display
    APP_NAME = 'Meter Helper'
    APP_VERSION = '1.0.0'
    APP_BUILD_DATE = '2026-04-16'

    SECRET_KEY = os.getenv('SECRET_KEY')
    JWT_SECRET_KEY = os.getenv('JWT_SECRET_KEY')
    JWT_ISSUER = os.getenv('JWT_ISSUER', 'LTControlServer')
    JWT_AUDIENCE = os.getenv('JWT_AUDIENCE', 'LTControlServerUsers')
    JWT_EXPIRY_MINUTES = int(os.getenv('JWT_EXPIRY_MINUTES', '60'))
    RELAY_SHARED_SECRET = os.getenv('RELAY_SHARED_SECRET')
    # 修改时间：2026-06-16  修改原因：新增 TCP 中转设备接入端口配置
    RELAY_TCP_PORT = int(os.getenv('RELAY_TCP_PORT', '5001'))
    RELAY_TCP_HOST = os.getenv('RELAY_TCP_HOST', '0.0.0.0')
    # 修改时间：2026-06-17  修改原因：新增接收调试 TCP 监听端口，独立于正式 TCP 入库端口
    DEBUG_RECEIVER_TCP_PORT = int(os.getenv('DEBUG_RECEIVER_TCP_PORT', '5002'))
    DEBUG_RECEIVER_TCP_HOST = os.getenv('DEBUG_RECEIVER_TCP_HOST', '0.0.0.0')
    DASHBOARD_BASE_URL = os.getenv('DASHBOARD_BASE_URL', '/api/dashboard/board')
    # 修改时间：2026-07-14  修改原因：集中说明服务端三类存储配置，避免阅读时混淆。
    # Redis：原始包只做短期实时缓存；另有每测试一个的轻量累计管理对象，
    # 正常随测试释放并以一年 TTL 防止异常遗留。正式数据仍以 SQLite 为准。
    REDIS_URL = os.getenv('REDIS_URL', '')
    REDIS_MAX_CONNECTIONS = int(os.getenv('REDIS_MAX_CONNECTIONS', '500'))
    # Production concurrency topology. Web/TCP processes enqueue all mutations
    # of a measurement SQLite file; dedicated partition workers are the only
    # processes allowed to own SessionSqliteWriter instances.
    PROCESS_ROLE = os.getenv('PROCESS_ROLE', 'web').strip().lower()
    MEASUREMENT_WRITE_MODE = os.getenv('MEASUREMENT_WRITE_MODE', 'sync').strip().lower()
    MEASUREMENT_WRITE_PARTITIONS = int(os.getenv('MEASUREMENT_WRITE_PARTITIONS', '16'))
    # Optional comma/range assignment for horizontally split writer services,
    # e.g. "0-7" and "8-15". Empty means this service competes for all leases.
    MEASUREMENT_WRITE_PARTITION_SET = os.getenv('MEASUREMENT_WRITE_PARTITION_SET', '').strip()
    MEASUREMENT_WRITE_RESULT_TIMEOUT_SECONDS = int(
        os.getenv('MEASUREMENT_WRITE_RESULT_TIMEOUT_SECONDS', '30')
    )
    MEASUREMENT_WRITE_SEAL_TIMEOUT_SECONDS = int(
        os.getenv('MEASUREMENT_WRITE_SEAL_TIMEOUT_SECONDS', '300')
    )
    MEASUREMENT_WRITE_STREAM_MAXLEN = int(
        os.getenv('MEASUREMENT_WRITE_STREAM_MAXLEN', '5000')
    )
    MEASUREMENT_WRITE_MAX_PENDING = int(
        os.getenv('MEASUREMENT_WRITE_MAX_PENDING', '2000')
    )
    MEASUREMENT_WRITE_MAX_PENDING_BYTES = int(
        os.getenv('MEASUREMENT_WRITE_MAX_PENDING_BYTES', str(64 * 1024 * 1024))
    )
    MEASUREMENT_WRITE_CLAIM_IDLE_MS = int(
        os.getenv('MEASUREMENT_WRITE_CLAIM_IDLE_MS', '60000')
    )
    MEASUREMENT_WRITE_READ_BATCH_SIZE = int(
        os.getenv('MEASUREMENT_WRITE_READ_BATCH_SIZE', '32')
    )
    MEASUREMENT_WRITE_WORKER_THREADS = int(
        os.getenv('MEASUREMENT_WRITE_WORKER_THREADS', '16')
    )
    MEASUREMENT_WRITE_MAX_INFLIGHT_PER_SESSION = int(
        os.getenv('MEASUREMENT_WRITE_MAX_INFLIGHT_PER_SESSION', '4')
    )
    DISTRIBUTED_COORDINATION_REQUIRED = os.getenv(
        'DISTRIBUTED_COORDINATION_REQUIRED', 'false'
    ).lower() == 'true'
    # Embedded listeners are convenient in local development but must be off
    # for multi-worker Gunicorn. Production runs them as separate services.
    START_EMBEDDED_TCP_SERVICES = os.getenv(
        'START_EMBEDDED_TCP_SERVICES', 'true'
    ).lower() == 'true'
    # SQLite：每个测量会话一份正式原始数据文件，保存高频 measurement_records。
    MEASUREMENT_REPORT_DIR = os.path.join(
        os.path.abspath(os.path.dirname(__file__)),
        os.getenv('MEASUREMENT_REPORT_DIR', 'data/measurement_reports'),
    )
    MEASUREMENT_HOT_CACHE_TTL_SECONDS = int(
        os.getenv('MEASUREMENT_HOT_CACHE_TTL_SECONDS', '60')
    )
    # 每个活动测试一个轻量 Redis 管理对象。正常在封存/放弃时删除；一年 TTL
    # 只用于进程崩溃、连接异常断开等未执行清理流程的极端情况。
    MEASUREMENT_MANAGEMENT_TTL_SECONDS = int(
        os.getenv('MEASUREMENT_MANAGEMENT_TTL_SECONDS', str(365 * 24 * 60 * 60))
    )
    # 并发上传会在单会话写线程中做 group commit，降低 SQLite fsync 次数。
    MEASUREMENT_SQLITE_GROUP_COMMIT_SIZE = int(
        os.getenv('MEASUREMENT_SQLITE_GROUP_COMMIT_SIZE', '100')
    )
    MEASUREMENT_SQLITE_GROUP_COMMIT_WAIT_MS = int(
        os.getenv('MEASUREMENT_SQLITE_GROUP_COMMIT_WAIT_MS', '20')
    )
    MEASUREMENT_SYNC_MAX_RECORDS = int(os.getenv('MEASUREMENT_SYNC_MAX_RECORDS', '5000'))
    MEASUREMENT_SYNC_MAX_BYTES = int(os.getenv('MEASUREMENT_SYNC_MAX_BYTES', str(1024 * 1024)))
    MEASUREMENT_SYNC_MAX_STREAMS = int(os.getenv('MEASUREMENT_SYNC_MAX_STREAMS', '100'))
    MEASUREMENT_SYNC_STREAM_MAX_BYTES = int(
        os.getenv('MEASUREMENT_SYNC_STREAM_MAX_BYTES', str(64 * 1024))
    )
    MEASUREMENT_UPLOAD_MAX_BYTES = int(
        os.getenv('MEASUREMENT_UPLOAD_MAX_BYTES', str(4 * 1024 * 1024))
    )
    MEASUREMENT_FILE_WARNING_BYTES = int(
        os.getenv('MEASUREMENT_FILE_WARNING_BYTES', str(2 * 1024 * 1024 * 1024))
    )
    MEASUREMENT_FILE_HARD_WARNING_BYTES = int(
        os.getenv('MEASUREMENT_FILE_HARD_WARNING_BYTES', str(5 * 1024 * 1024 * 1024))
    )
    # 低于该空闲比例时拒绝新测量批次；测试可设为 0，避免依赖运行机器磁盘状态。
    MEASUREMENT_MIN_FREE_RATIO = float(os.getenv('MEASUREMENT_MIN_FREE_RATIO', '0.10'))
    REPORT_MAX_DOWNLOAD_BYTES = int(
        os.getenv('REPORT_MAX_DOWNLOAD_BYTES', str(20 * 1024 * 1024 * 1024))
    )
    REPORT_MAX_CONCURRENT_DOWNLOADS_PER_USER = int(
        os.getenv('REPORT_MAX_CONCURRENT_DOWNLOADS_PER_USER', '2')
    )
    REPORT_DOWNLOAD_BYTES_PER_SECOND = int(
        os.getenv('REPORT_DOWNLOAD_BYTES_PER_SECOND', str(20 * 1024 * 1024))
    )
    # 修改时间：2026-07-09  修改原因：支持部署后临时查看 Swagger/OpenAPI 接口文档，正式发布可通过环境变量关闭。
    API_DOCS_ENABLED = os.getenv('API_DOCS_ENABLED', 'false').lower() == 'true'
    API_DOCS_TITLE = os.getenv('API_DOCS_TITLE', 'LTControl Server API')
    MONITOR_LIVE_CACHE_TTL_SECONDS = int(os.getenv('MONITOR_LIVE_CACHE_TTL_SECONDS', '60'))
    MONITOR_LIVE_CACHE_MAX_PACKETS = int(os.getenv('MONITOR_LIVE_CACHE_MAX_PACKETS', '5000'))
    MONITOR_SNAPSHOT_CACHE_TTL_SECONDS = int(os.getenv('MONITOR_SNAPSHOT_CACHE_TTL_SECONDS', '3'))
    # 修改时间：2026-05-31  修改原因：增加卡密防暴力与支付回调安全控制配置
    CARD_ACTIVATE_FAIL_LIMIT = int(os.getenv('CARD_ACTIVATE_FAIL_LIMIT', '15'))
    CARD_ACTIVATE_FAIL_WINDOW_SECONDS = int(os.getenv('CARD_ACTIVATE_FAIL_WINDOW_SECONDS', '600'))
    PAYMENT_NOTIFY_MAX_AGE_SECONDS = int(os.getenv('PAYMENT_NOTIFY_MAX_AGE_SECONDS', '300'))
    BILLING_ENABLE_MOCK_PAID = os.getenv('BILLING_ENABLE_MOCK_PAID', 'false').lower() == 'true'
    # 修改时间：2026-05-31  修改原因：新增支付安全配置：敏感字段加密、回调防护、订单过期控制
    PAYMENT_FIELD_ENCRYPTION_KEY = os.getenv('PAYMENT_FIELD_ENCRYPTION_KEY')
    ORDER_EXPIRE_MINUTES = int(os.getenv('ORDER_EXPIRE_MINUTES', '15'))
    PAYMENT_NOTIFY_FAIL_BLOCK_THRESHOLD = int(os.getenv('PAYMENT_NOTIFY_FAIL_BLOCK_THRESHOLD', '10'))
    PAYMENT_NOTIFY_FAIL_WINDOW_SECONDS = int(os.getenv('PAYMENT_NOTIFY_FAIL_WINDOW_SECONDS', '300'))
    PAYMENT_NOTIFY_BLOCK_SECONDS = int(os.getenv('PAYMENT_NOTIFY_BLOCK_SECONDS', '900'))
    RELAY_ACTIVATION_CACHE_TTL_SECONDS = int(os.getenv('RELAY_ACTIVATION_CACHE_TTL_SECONDS', '60'))
    RELAY_ACTIVATION_CACHE_JITTER_PERCENT = int(
        os.getenv('RELAY_ACTIVATION_CACHE_JITTER_PERCENT', '10')
    )
    DEVICE_BINDING_CACHE_TTL_SECONDS = int(
        os.getenv('DEVICE_BINDING_CACHE_TTL_SECONDS', '60')
    )
    AUTH_RATE_LIMIT_REDIS_FAILURE_MODE = os.getenv(
        'AUTH_RATE_LIMIT_REDIS_FAILURE_MODE', 'block'
    ).strip().lower()
    RELAY_MAX_CONNECTIONS = int(os.getenv('RELAY_MAX_CONNECTIONS', '200'))

    # 默认管理员账号。数据库初始化时会幂等创建，不会覆盖已存在账号。
    ADMIN_LOGIN = os.getenv('ADMIN_LOGIN', 'admin')
    ADMIN_PASSWORD = os.getenv('ADMIN_PASSWORD', 'admin123')
    ADMIN_EMAIL = os.getenv('ADMIN_EMAIL', 'admin@ltcontrol.com')

    # 修改时间：2026-06-24  修改原因：为后台 session cookie 增加安全默认值，降低 XSS 读取 Cookie 与跨站携带风险。
    # 说明：SESSION_COOKIE_SECURE 默认仍可通过环境变量控制，便于本地 HTTP 调试；生产部署应设置为 true 并只走 HTTPS。
    SESSION_COOKIE_HTTPONLY = os.getenv('SESSION_COOKIE_HTTPONLY', 'true').lower() == 'true'
    SESSION_COOKIE_SAMESITE = os.getenv('SESSION_COOKIE_SAMESITE', 'Lax')
    SESSION_COOKIE_SECURE = os.getenv('SESSION_COOKIE_SECURE', 'false').lower() == 'true'
    REMEMBER_COOKIE_HTTPONLY = os.getenv('REMEMBER_COOKIE_HTTPONLY', 'true').lower() == 'true'
    REMEMBER_COOKIE_SAMESITE = os.getenv('REMEMBER_COOKIE_SAMESITE', 'Lax')
    REMEMBER_COOKIE_SECURE = os.getenv('REMEMBER_COOKIE_SECURE', 'false').lower() == 'true'

    # 修改时间：2026-06-24  修改原因：调试接收接口无认证且会记录原始报文，生产环境默认关闭，必须显式开启才可访问。
    DEBUG_RECEIVER_ENABLED = os.getenv('DEBUG_RECEIVER_ENABLED', 'false').lower() == 'true'
    DEBUG_RECEIVER_ALLOWED_ORIGINS = [
        origin.strip()
        for origin in os.getenv('DEBUG_RECEIVER_ALLOWED_ORIGINS', '').split(',')
        if origin.strip()
    ]

    # MySQL：SQLAlchemy 业务库，保存用户、设备、绑定、会话状态、计数和报告文件索引；
    # 不逐点保存当前新链路中的高频原始测量记录。
    DB_HOST = os.getenv('DB_HOST', '127.0.0.1')
    DB_PORT = int(os.getenv('DB_PORT', '3306'))
    DB_USER = os.getenv('DB_USER', 'root')
    DB_PASSWORD = os.getenv('DB_PASSWORD', 'root')
    DB_NAME = os.getenv('DB_NAME', 'ltcontrol')

    SQLALCHEMY_DATABASE_URI = (
        f"mysql+pymysql://{DB_USER}:{quote_plus(DB_PASSWORD)}@{DB_HOST}:{DB_PORT}/{DB_NAME}"
        "?charset=utf8mb4"
    )
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    SQLALCHEMY_ENGINE_OPTIONS = {
        # This is per process. Four web processes + writer + TCP at the defaults
        # cap at 120 connections, leaving headroom under MySQL's common 151 limit.
        'pool_size': int(os.getenv('DB_POOL_SIZE', '10')),
        'max_overflow': int(os.getenv('DB_MAX_OVERFLOW', '10')),
        'pool_timeout': int(os.getenv('DB_POOL_TIMEOUT', '15')),
        'pool_recycle': int(os.getenv('DB_POOL_RECYCLE', '1800')),
        'pool_pre_ping': True,
    }
    SQLALCHEMY_ECHO = False

    BASE_DIR = os.path.abspath(os.path.dirname(__file__))
    UPLOAD_DIR = os.path.join(BASE_DIR, os.getenv('UPLOAD_DIR', 'uploads'))
    ERROR_LOG_DIR = os.path.join(BASE_DIR, os.getenv('ERROR_LOG_DIR', 'error_logs'))

    MAX_CONTENT_LENGTH = 100 * 1024 * 1024  # 100MB

    # SMTP
    SMTP_SERVER = os.getenv('SMTP_SERVER', 'smtp.qq.com')
    SMTP_PORT = int(os.getenv('SMTP_PORT', '465'))
    SMTP_USE_SSL = os.getenv('SMTP_USE_SSL', 'true').lower() == 'true'
    SMTP_USERNAME = os.getenv('SMTP_USERNAME', '')
    SMTP_PASSWORD = os.getenv('SMTP_PASSWORD', '')
    SMTP_FROM_NAME = os.getenv('SMTP_FROM_NAME', 'Meter Helper')

    @classmethod
    def validate_secrets(cls):
        missing = [
            name for name in (
                'SECRET_KEY',
                'JWT_SECRET_KEY',
                'RELAY_SHARED_SECRET',
                'PAYMENT_FIELD_ENCRYPTION_KEY',
            )
            if not getattr(cls, name)
        ]
        if missing:
            raise RuntimeError(f'Missing required secret config: {", ".join(missing)}')
        if cls.SECRET_KEY == cls.JWT_SECRET_KEY:
            raise RuntimeError('SECRET_KEY and JWT_SECRET_KEY must be different')
        if cls.MEASUREMENT_WRITE_MODE not in ('sync', 'redis_stream'):
            raise RuntimeError('MEASUREMENT_WRITE_MODE must be sync or redis_stream')
        if cls.MEASUREMENT_WRITE_MODE == 'redis_stream' and not cls.REDIS_URL:
            raise RuntimeError('REDIS_URL is required when MEASUREMENT_WRITE_MODE=redis_stream')
        if not 1 <= cls.MEASUREMENT_WRITE_PARTITIONS <= 256:
            raise RuntimeError('MEASUREMENT_WRITE_PARTITIONS must be between 1 and 256')
        if cls.MEASUREMENT_WRITE_STREAM_MAXLEN < cls.MEASUREMENT_WRITE_MAX_PENDING:
            raise RuntimeError(
                'MEASUREMENT_WRITE_STREAM_MAXLEN must be >= MEASUREMENT_WRITE_MAX_PENDING'
            )
        if cls.PROCESS_ROLE not in ('web', 'sse', 'writer', 'tcp'):
            raise RuntimeError('PROCESS_ROLE must be web, sse, writer, or tcp')
        if cls.AUTH_RATE_LIMIT_REDIS_FAILURE_MODE not in ('block', 'local'):
            raise RuntimeError(
                'AUTH_RATE_LIMIT_REDIS_FAILURE_MODE must be block or local'
            )
        if os.getenv('FLASK_ENV', 'production').lower() == 'production':
            weak = []
            if cls.ADMIN_PASSWORD == 'admin123':
                weak.append('ADMIN_PASSWORD')
            if cls.DB_PASSWORD == 'root':
                weak.append('DB_PASSWORD')
            if weak:
                raise RuntimeError(f'Insecure production default config: {", ".join(weak)}')
