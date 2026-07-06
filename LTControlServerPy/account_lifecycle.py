from models.data import (
    DataCollectionRecord,
    DataCollectionPacket,
    RawDataCollectionRecord,
    RawDataCollectionPacket,
    DataInspectionRecord,
    DataInspectionPoint,
    DataInspectionPacket,
)
from models.device import (
    ActivationCode,
    BillingOrder,
    Device,
    DeviceBinding,
    DeviceShareInvitation,
    DeviceStreamMeta,
    RelayIngressRecord,
)
from models.log import (
    CardActivationAttempt,
    LoginLog,
    PageView,
    SyncLog,
    VerificationCode,
)
from models.measurement import MeasurementData, MonitorMeasurementSession
from models.membership import (
    ActivationCard,
    DeviceMembership,
    MembershipRecord,
    UserMembership,
)
from models.config import UserProfileConfig
from models.user import UserRole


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


def hard_delete_user_account(user):
    """Permanently delete a user and data owned by that account."""
    user_code = user.login_name
    user_email = user.email
    user_id = user.id

    owned_device_ids = [
        row[0]
        for row in DeviceBinding.query.with_entities(DeviceBinding.device_id)
        .filter_by(user_id=user_id, is_owner=True)
        .all()
    ]
    user_session_ids = [
        row[0]
        for row in MonitorMeasurementSession.query.with_entities(MonitorMeasurementSession.id)
        .filter_by(user_id=user_id)
        .all()
    ]

    collection_record_uids = [
        row[0]
        for row in DataCollectionRecord.query.with_entities(DataCollectionRecord.uid)
        .filter_by(user_code=user_code)
        .all()
    ]
    raw_record_uids = [
        row[0]
        for row in RawDataCollectionRecord.query.with_entities(RawDataCollectionRecord.uid)
        .filter_by(user_code=user_code)
        .all()
    ]
    inspection_record_uids = [
        row[0]
        for row in DataInspectionRecord.query.with_entities(DataInspectionRecord.uid)
        .filter_by(user_code=user_code)
        .all()
    ]
    inspection_point_uids = [
        row[0]
        for row in DataInspectionPoint.query.with_entities(DataInspectionPoint.uid)
        .filter(
            (DataInspectionPoint.user_code == user_code)
            | (DataInspectionPoint.data_inspection_record_uid.in_(inspection_record_uids))
        )
        .all()
    ]

    DataCollectionPacket.query.filter(
        (DataCollectionPacket.user_code == user_code)
        | (DataCollectionPacket.data_collection_record_uid.in_(collection_record_uids))
    ).delete(synchronize_session=False)
    DataCollectionRecord.query.filter_by(user_code=user_code).delete(synchronize_session=False)

    RawDataCollectionPacket.query.filter(
        (RawDataCollectionPacket.user_code == user_code)
        | (RawDataCollectionPacket.raw_data_collection_record_uid.in_(raw_record_uids))
    ).delete(synchronize_session=False)
    RawDataCollectionRecord.query.filter_by(user_code=user_code).delete(synchronize_session=False)

    DataInspectionPacket.query.filter(
        (DataInspectionPacket.user_code == user_code)
        | (DataInspectionPacket.data_inspection_point_uid.in_(inspection_point_uids))
    ).delete(synchronize_session=False)
    DataInspectionPoint.query.filter(
        (DataInspectionPoint.user_code == user_code)
        | (DataInspectionPoint.data_inspection_record_uid.in_(inspection_record_uids))
    ).delete(synchronize_session=False)
    DataInspectionRecord.query.filter_by(user_code=user_code).delete(synchronize_session=False)

    SyncLog.query.filter_by(user_name=user_code).delete(synchronize_session=False)
    LoginLog.query.filter(
        (LoginLog.user_id == str(user_id)) | (LoginLog.login_name == user_code)
    ).delete(synchronize_session=False)
    PageView.query.filter(
        (PageView.user_id == str(user_id)) | (PageView.login_name == user_code)
    ).delete(synchronize_session=False)
    if user_email:
        VerificationCode.query.filter_by(email=user_email).delete(synchronize_session=False)

    CardActivationAttempt.query.filter_by(user_id=user_id).delete(synchronize_session=False)
    UserMembership.query.filter_by(user_id=user_id).delete(synchronize_session=False)
    # 修改时间：2026-07-06  修改原因：账号硬删除时同步删除账号级个人中心配置，避免新注册同名账号继承旧账号设置。
    UserProfileConfig.query.filter_by(user_id=user_id).delete(synchronize_session=False)
    MembershipRecord.query.filter(
        (MembershipRecord.user_id == user_id)
        | (MembershipRecord.operator_id == user_id)
        | (MembershipRecord.device_id.in_(owned_device_ids))
    ).delete(synchronize_session=False)

    BillingOrder.query.filter_by(user_id=user_id).delete(synchronize_session=False)
    ActivationCode.query.filter_by(used_by_user_id=user_id).update(
        {'is_used': False, 'used_by_user_id': None, 'used_at': None},
        synchronize_session=False,
    )
    ActivationCard.query.filter(
        (ActivationCard.used_by_user_id == user_id)
        | (ActivationCard.used_by_device_id.in_(owned_device_ids))
    ).update(
        {
            'is_used': False,
            'used_by_user_id': None,
            'used_by_device_id': None,
            'used_at': None,
        },
        synchronize_session=False,
    )
    ActivationCard.query.filter_by(disabled_by_user_id=user_id).update(
        {'disabled_by_user_id': None},
        synchronize_session=False,
    )

    MeasurementData.query.filter(MeasurementData.session_id.in_(user_session_ids)).delete(
        synchronize_session=False
    )
    RelayIngressRecord.query.filter(RelayIngressRecord.session_id.in_(user_session_ids)).delete(
        synchronize_session=False
    )

    if owned_device_ids:
        owned_business_ids = [
            row[0]
            for row in Device.query.with_entities(Device.business_device_id)
            .filter(Device.id.in_(owned_device_ids))
            .all()
        ]
        MeasurementData.query.filter(
            (MeasurementData.device_id.in_(owned_device_ids))
            | (MeasurementData.business_device_id.in_(owned_business_ids))
        ).delete(synchronize_session=False)
        RelayIngressRecord.query.filter(
            RelayIngressRecord.device_id.in_(owned_device_ids)
        ).delete(synchronize_session=False)
        MonitorMeasurementSession.query.filter(
            (MonitorMeasurementSession.user_id == user_id)
            | (MonitorMeasurementSession.device_id.in_(owned_device_ids))
        ).delete(synchronize_session=False)
        DeviceStreamMeta.query.filter(DeviceStreamMeta.device_id.in_(owned_device_ids)).delete(
            synchronize_session=False
        )
        DeviceMembership.query.filter(DeviceMembership.device_id.in_(owned_device_ids)).delete(
            synchronize_session=False
        )
        DeviceShareInvitation.query.filter(
            (DeviceShareInvitation.device_id.in_(owned_device_ids))
            | (DeviceShareInvitation.from_user_id == user_id)
            | (DeviceShareInvitation.to_user_id == user_id)
        ).delete(synchronize_session=False)
        DeviceBinding.query.filter(DeviceBinding.device_id.in_(owned_device_ids)).delete(
            synchronize_session=False
        )
        Device.query.filter(Device.id.in_(owned_device_ids)).delete(synchronize_session=False)
    else:
        MonitorMeasurementSession.query.filter_by(user_id=user_id).delete(synchronize_session=False)
        DeviceShareInvitation.query.filter(
            (DeviceShareInvitation.from_user_id == user_id)
            | (DeviceShareInvitation.to_user_id == user_id)
        ).delete(synchronize_session=False)

    DeviceBinding.query.filter_by(user_id=user_id).delete(synchronize_session=False)
    UserRole.query.filter_by(user_id=user_id).delete(synchronize_session=False)
