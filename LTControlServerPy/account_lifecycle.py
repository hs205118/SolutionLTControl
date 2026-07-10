from extensions import db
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
    PaymentNotifyEvent,
    SyncLog,
    VerificationCode,
)
from models.measurement import MeasurementData, MonitorMeasurementSession
from models.membership import (
    ActivationCard,
    ActivationCardUsage,
    DeviceMembership,
    MembershipRecord,
    UserMembership,
)
from models.config import DataQuotaStat, Language, SettingConfig, UserProfileConfig
from models.user import UserRole


class AccountDeletionInvariantError(RuntimeError):
    """Raised when account deletion leaves scoped data behind."""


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


def _count_residuals(label, query, residuals):
    count = query.count()
    if count:
        residuals[label] = count


def _assert_user_account_data_cleared(scope):
    """Verify user scoped data is gone before the user row itself is deleted."""
    user_id = scope['user_id']
    user_code = scope['user_code']
    user_email = scope['user_email']
    owned_device_ids = scope['owned_device_ids']
    owned_business_ids = scope['owned_business_ids']
    user_session_ids = scope['user_session_ids']
    user_order_nos = scope['user_order_nos']

    residuals = {}
    for label, model in (
        ('采集记录', DataCollectionRecord),
        ('采集数据包', DataCollectionPacket),
        ('原始采集记录', RawDataCollectionRecord),
        ('原始采集数据包', RawDataCollectionPacket),
        ('巡检记录', DataInspectionRecord),
        ('巡检点位', DataInspectionPoint),
        ('巡检数据包', DataInspectionPacket),
    ):
        _count_residuals(label, model.query.filter_by(user_code=user_code), residuals)

    _count_residuals('同步日志', SyncLog.query.filter_by(user_name=user_code), residuals)
    _count_residuals(
        '登录日志',
        LoginLog.query.filter((LoginLog.user_id == str(user_id)) | (LoginLog.login_name == user_code)),
        residuals,
    )
    _count_residuals(
        '访问日志',
        PageView.query.filter((PageView.user_id == str(user_id)) | (PageView.login_name == user_code)),
        residuals,
    )
    if user_email:
        _count_residuals('邮箱验证码', VerificationCode.query.filter_by(email=user_email), residuals)

    _count_residuals('卡密激活尝试', CardActivationAttempt.query.filter_by(user_id=user_id), residuals)
    _count_residuals('用户会员状态', UserMembership.query.filter_by(user_id=user_id), residuals)
    _count_residuals('个人中心配置', UserProfileConfig.query.filter_by(user_id=user_id), residuals)
    _count_residuals(
        '数据容量统计',
        DataQuotaStat.query.filter(
            (DataQuotaStat.user_id == user_id) | (DataQuotaStat.user_code == user_code)
        ),
        residuals,
    )
    _count_residuals(
        '卡密使用明细',
        ActivationCardUsage.query.filter(
            (ActivationCardUsage.user_id == user_id)
            | (ActivationCardUsage.device_id.in_(owned_device_ids))
        ),
        residuals,
    )
    _count_residuals(
        '会员激活记录',
        MembershipRecord.query.filter(
            (MembershipRecord.user_id == user_id)
            | (MembershipRecord.operator_id == user_id)
            | (MembershipRecord.device_id.in_(owned_device_ids))
        ),
        residuals,
    )
    _count_residuals('订单记录', BillingOrder.query.filter_by(user_id=user_id), residuals)
    _count_residuals('激活码占用', ActivationCode.query.filter_by(used_by_user_id=user_id), residuals)
    _count_residuals(
        '激活卡占用',
        ActivationCard.query.filter(
            (ActivationCard.used_by_user_id == user_id)
            | (ActivationCard.disabled_by_user_id == user_id)
            | (ActivationCard.used_by_device_id.in_(owned_device_ids))
        ),
        residuals,
    )
    if user_order_nos:
        _count_residuals(
            '支付回调事件',
            PaymentNotifyEvent.query.filter(PaymentNotifyEvent.order_no.in_(user_order_nos)),
            residuals,
        )

    _count_residuals('测量会话', MonitorMeasurementSession.query.filter_by(user_id=user_id), residuals)
    if user_session_ids:
        _count_residuals(
            '会话测量数据',
            MeasurementData.query.filter(MeasurementData.session_id.in_(user_session_ids)),
            residuals,
        )
        _count_residuals(
            '会话中转上报',
            RelayIngressRecord.query.filter(RelayIngressRecord.session_id.in_(user_session_ids)),
            residuals,
        )
    if owned_device_ids:
        _count_residuals('名下设备', Device.query.filter(Device.id.in_(owned_device_ids)), residuals)
        _count_residuals(
            '设备流元数据',
            DeviceStreamMeta.query.filter(DeviceStreamMeta.device_id.in_(owned_device_ids)),
            residuals,
        )
        _count_residuals(
            '设备会员状态',
            DeviceMembership.query.filter(DeviceMembership.device_id.in_(owned_device_ids)),
            residuals,
        )
        _count_residuals(
            '设备绑定',
            DeviceBinding.query.filter(
                (DeviceBinding.user_id == user_id) | (DeviceBinding.device_id.in_(owned_device_ids))
            ),
            residuals,
        )
        _count_residuals(
            '设备共享邀请',
            DeviceShareInvitation.query.filter(
                (DeviceShareInvitation.device_id.in_(owned_device_ids))
                | (DeviceShareInvitation.from_user_id == user_id)
                | (DeviceShareInvitation.to_user_id == user_id)
            ),
            residuals,
        )
        _count_residuals(
            '设备中转上报',
            RelayIngressRecord.query.filter(RelayIngressRecord.device_id.in_(owned_device_ids)),
            residuals,
        )
        _count_residuals(
            '设备测量数据',
            MeasurementData.query.filter(
                (MeasurementData.device_id.in_(owned_device_ids))
                | (MeasurementData.business_device_id.in_(owned_business_ids))
            ),
            residuals,
        )
    else:
        _count_residuals(
            '设备共享邀请',
            DeviceShareInvitation.query.filter(
                (DeviceShareInvitation.from_user_id == user_id)
                | (DeviceShareInvitation.to_user_id == user_id)
            ),
            residuals,
        )
        _count_residuals('设备绑定', DeviceBinding.query.filter_by(user_id=user_id), residuals)

    _count_residuals('用户角色', UserRole.query.filter_by(user_id=user_id), residuals)
    _count_residuals('语言包发布人', Language.query.filter_by(published_by_user_id=user_id), residuals)
    _count_residuals(
        '配置发布人', SettingConfig.query.filter_by(published_by_user_id=user_id), residuals
    )

    if residuals:
        detail = ', '.join(f'{label}:{count}' for label, count in sorted(residuals.items()))
        raise AccountDeletionInvariantError(f'账号数据未完全清理，已回滚注销操作。残留: {detail}')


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
    owned_business_ids = [
        row[0]
        for row in Device.query.with_entities(Device.business_device_id)
        .filter(Device.id.in_(owned_device_ids))
        .all()
    ]
    user_session_ids = [
        row[0]
        for row in MonitorMeasurementSession.query.with_entities(MonitorMeasurementSession.id)
        .filter_by(user_id=user_id)
        .all()
    ]
    user_order_nos = [
        row[0]
        for row in BillingOrder.query.with_entities(BillingOrder.order_no)
        .filter_by(user_id=user_id)
        .all()
    ]
    deletion_scope = {
        'user_id': user_id,
        'user_code': user_code,
        'user_email': user_email,
        'owned_device_ids': owned_device_ids,
        'owned_business_ids': owned_business_ids,
        'user_session_ids': user_session_ids,
        'user_order_nos': user_order_nos,
    }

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
    # 修改时间：2026-07-10  修改原因：容量统计同时按 user_id 和账号名作用域保存，注销时必须一并清理，避免外键阻止删除或同名新账号继承旧缓存。
    DataQuotaStat.query.filter(
        (DataQuotaStat.user_id == user_id) | (DataQuotaStat.user_code == user_code)
    ).delete(synchronize_session=False)

    membership_record_query = MembershipRecord.query.filter(
        (MembershipRecord.user_id == user_id)
        | (MembershipRecord.operator_id == user_id)
        | (MembershipRecord.device_id.in_(owned_device_ids))
    )
    membership_record_ids = [row[0] for row in membership_record_query.with_entities(MembershipRecord.id).all()]

    # 修改时间：2026-07-10  修改原因：卡密使用明细外键关联用户、设备和会员记录，必须在这些父记录之前删除，否则 MySQL 会返回外键约束错误并导致注销 500。
    usage_query = ActivationCardUsage.query.filter(
        (ActivationCardUsage.user_id == user_id)
        | (ActivationCardUsage.device_id.in_(owned_device_ids))
        | (ActivationCardUsage.membership_record_id.in_(membership_record_ids))
    )
    affected_card_ids = list({
        row[0]
        for row in usage_query.with_entities(ActivationCardUsage.card_id).all()
        if row[0] is not None
    })
    usage_query.delete(synchronize_session=False)
    membership_record_query.delete(synchronize_session=False)

    BillingOrder.query.filter_by(user_id=user_id).delete(synchronize_session=False)
    if user_order_nos:
        # 修改时间：2026-07-08  修改原因：账号注销事务中同步清理该账号订单对应的支付回调事件，避免订单已删但回调审计数据残留。
        PaymentNotifyEvent.query.filter(PaymentNotifyEvent.order_no.in_(user_order_nos)).delete(
            synchronize_session=False
        )
    ActivationCode.query.filter_by(used_by_user_id=user_id).update(
        {'is_used': False, 'used_by_user_id': None, 'used_at': None},
        synchronize_session=False,
    )
    legacy_card_ids = [
        row[0]
        for row in ActivationCard.query.with_entities(ActivationCard.id)
        .filter(
            (ActivationCard.used_by_user_id == user_id)
            | (ActivationCard.used_by_device_id.in_(owned_device_ids))
        )
        .all()
    ]
    # 多设备卡可能仍被其他账号使用；删除本账号的明细后按剩余明细重建兼容字段，不能把整张卡误标成未使用。
    for card_id in set(affected_card_ids + legacy_card_ids):
        card = db.session.get(ActivationCard, card_id)
        if not card:
            continue
        remaining_query = ActivationCardUsage.query.filter_by(card_id=card_id, is_deleted=False)
        remaining_count = remaining_query.count()
        latest_usage = remaining_query.order_by(ActivationCardUsage.id.desc()).first()
        card.is_used = remaining_count >= card.activation_limit_effective
        card.used_by_user_id = latest_usage.user_id if latest_usage else None
        card.used_by_device_id = latest_usage.device_id if latest_usage else None
        card.used_at = latest_usage.activated_at if latest_usage else None
    ActivationCard.query.filter_by(disabled_by_user_id=user_id).update(
        {'disabled_by_user_id': None},
        synchronize_session=False,
    )

    # 语言包和系统配置属于全局数据，只解除已删除用户的发布人引用，不删除全局内容。
    Language.query.filter_by(published_by_user_id=user_id).update(
        {'published_by_user_id': None}, synchronize_session=False
    )
    SettingConfig.query.filter_by(published_by_user_id=user_id).update(
        {'published_by_user_id': None}, synchronize_session=False
    )

    MeasurementData.query.filter(MeasurementData.session_id.in_(user_session_ids)).delete(
        synchronize_session=False
    )
    RelayIngressRecord.query.filter(RelayIngressRecord.session_id.in_(user_session_ids)).delete(
        synchronize_session=False
    )

    if owned_device_ids:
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
    # 修改时间：2026-07-08  修改原因：注销账号必须在同一事务内先确认账号作用域数据已清空，再允许上层删除 users 记录并提交。
    db.session.flush()
    _assert_user_account_data_cleared(deletion_scope)
    # 删除持久化容量统计后同步失效进程内缓存，确保同名账号重新注册时从空数据重新计算。
    from data_quota import clear_quota_cache
    clear_quota_cache()
    return deletion_scope
