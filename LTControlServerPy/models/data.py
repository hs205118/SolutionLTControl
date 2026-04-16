from extensions import db
from models.base import DataBaseRecordModel, DataBasePacketModel, BaseSyncModel, RootSyncModel


class DataCollectionRecord(DataBaseRecordModel):
    __tablename__ = 'data_collection_records'

    mt_code = db.Column(db.Integer, nullable=True)
    mt_name = db.Column(db.String(200), nullable=True)
    show_name = db.Column(db.String(200), nullable=True)


class DataCollectionPacket(DataBasePacketModel):
    __tablename__ = 'data_collection_packets'

    data_collection_record_uid = db.Column(db.String(64), nullable=True, index=True)
    unite_code = db.Column(db.Integer, nullable=True)
    unite_name = db.Column(db.String(200), nullable=True)


class RawDataCollectionRecord(RootSyncModel):
    __tablename__ = 'raw_data_collection_records'

    show_name = db.Column(db.String(200), nullable=True)


class RawDataCollectionPacket(DataBasePacketModel):
    __tablename__ = 'raw_data_collection_packets'

    # 2026-04-16: Use LargeBinary(length) to force LONGBLOB in MySQL, default BLOB only supports 64KB
    raw_data = db.Column(db.LargeBinary(length=16*1024*1024), nullable=True)
    raw_data_collection_record_uid = db.Column(db.String(64), nullable=True, index=True)


class DataInspectionRecord(DataBaseRecordModel):
    __tablename__ = 'data_inspection_records'

    # 2026-04-16: Use LargeBinary(length) to force LONGBLOB in MySQL for photos up to 16MB
    # Root cause of sync failure: BLOB(64KB) cannot store JPEG photos (~1-5MB)
    photo = db.Column(db.LargeBinary(length=16*1024*1024), nullable=True)
    inspection_time = db.Column(db.DateTime, nullable=True)
    location = db.Column(db.String(500), nullable=True)
    inspection_person = db.Column(db.String(100), nullable=True)
    inspection_name = db.Column(db.String(200), nullable=True)
    inspection_mark = db.Column(db.String(500), nullable=True)


class DataInspectionPoint(BaseSyncModel):
    __tablename__ = 'data_inspection_points'

    mt_code = db.Column(db.Integer, nullable=True)
    mt_name = db.Column(db.String(200), nullable=True)
    unite_code = db.Column(db.Integer, nullable=True)
    unite_name = db.Column(db.String(200), nullable=True)
    data_inspection_record_uid = db.Column(db.String(64), nullable=True, index=True)
    point_name = db.Column(db.String(200), nullable=True)
    point_mark = db.Column(db.String(500), nullable=True)
    point_order = db.Column(db.Integer, nullable=True)
    show_name = db.Column(db.String(200), nullable=True)


class DataInspectionPacket(DataBasePacketModel):
    __tablename__ = 'data_inspection_packets'

    data_inspection_point_uid = db.Column(db.String(64), nullable=True, index=True)
