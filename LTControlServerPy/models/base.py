import uuid
from datetime import datetime, timezone
from extensions import db


class BaseModel(db.Model):
    __abstract__ = True

    id = db.Column(db.Integer, primary_key=True, autoincrement=True)
    uid = db.Column(db.String(64), default=lambda: str(uuid.uuid4()), nullable=False, index=True)
    create_date_time = db.Column(db.DateTime, default=lambda: datetime.now(timezone.utc))
    update_date_time = db.Column(db.DateTime, nullable=True)
    is_deleted = db.Column(db.Boolean, default=False, nullable=False)


class BaseSyncModel(BaseModel):
    __abstract__ = True

    server_update_time = db.Column(db.DateTime, nullable=True)
    user_code = db.Column(db.String(50), nullable=True, index=True)
    version = db.Column(db.Integer, default=0)


class RootSyncModel(BaseSyncModel):
    __abstract__ = True

    data_status = db.Column(db.Integer, default=0)
    sync_status = db.Column(db.Integer, default=0)


class DataBaseRecordModel(RootSyncModel):
    __abstract__ = True


class DataBasePacketModel(BaseSyncModel):
    __abstract__ = True

    decimal_places = db.Column(db.Integer, default=0)
    value = db.Column(db.Float, default=0.0)
