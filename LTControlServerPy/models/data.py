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

    raw_data = db.Column(db.LargeBinary, nullable=True)
    raw_data_collection_record_uid = db.Column(db.String(64), nullable=True, index=True)


class DataInspectionRecord(DataBaseRecordModel):
    __tablename__ = 'data_inspection_records'

    photo = db.Column(db.LargeBinary, nullable=True)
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
