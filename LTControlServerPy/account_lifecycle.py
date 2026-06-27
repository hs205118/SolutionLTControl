from models.data import (
    DataCollectionRecord,
    DataCollectionPacket,
    RawDataCollectionRecord,
    RawDataCollectionPacket,
    DataInspectionRecord,
    DataInspectionPoint,
    DataInspectionPacket,
)
from models.log import SyncLog, LoginLog, PageView


def move_user_scoped_string_data(from_user_code: str, to_user_code: str, now):
    """Move rows that are scoped by login_name instead of user_id."""
    if not from_user_code or not to_user_code or from_user_code == to_user_code:
        return

    for model in (
        DataCollectionRecord,
        DataCollectionPacket,
        RawDataCollectionRecord,
        RawDataCollectionPacket,
        DataInspectionRecord,
        DataInspectionPoint,
        DataInspectionPacket,
    ):
        model.query.filter(model.user_code == from_user_code).update(
            {'user_code': to_user_code, 'update_date_time': now},
            synchronize_session=False,
        )

    SyncLog.query.filter(SyncLog.user_name == from_user_code).update(
        {'user_name': to_user_code, 'update_date_time': now},
        synchronize_session=False,
    )
    LoginLog.query.filter(LoginLog.login_name == from_user_code).update(
        {'login_name': to_user_code, 'update_date_time': now},
        synchronize_session=False,
    )
    PageView.query.filter(PageView.login_name == from_user_code).update(
        {'login_name': to_user_code, 'update_date_time': now},
        synchronize_session=False,
    )
