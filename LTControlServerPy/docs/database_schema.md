# 服务端数据库结构说明

本文档根据 `LTControlServerPy/models/*.py`、`app.py` 中的迁移逻辑，以及相关 API/Service 使用方式整理。当前服务端使用 Flask-SQLAlchemy 定义数据模型，启动时通过 `db.create_all()` 创建缺失表，并通过 `_migrate_schema()` 补齐历史库字段。

## 总览

当前服务端模型共 42 张表，按业务域可分为：

| 模块 | 表 |
| --- | --- |
| 账号与权限 | `users`, `roles`, `user_roles`, `menus`, `role_menus` |
| 设备与监控看板 | `devices`, `device_bindings`, `device_stream_meta`, `relay_ingress_records`, `device_share_invitations`, `monitor_measurement_sessions`, `measurement_data` |
| 客户端数据同步 | `data_collection_records`, `data_collection_packets`, `raw_data_collection_records`, `raw_data_collection_packets`, `data_inspection_records`, `data_inspection_points`, `data_inspection_packets`, `sync_logs`, `data_quota_stats` |
| 会员、激活与支付 | `payment_accounts`, `membership_plans`, `activation_card_categories`, `activation_cards`, `activation_codes`, `billing_orders`, `membership_records`, `device_memberships`, `user_memberships`, `card_activation_attempts`, `payment_notify_events`, `payment_notify_ip_blocks` |
| 配置与发布 | `languages`, `setting_configs`, `apps`, `system_configs`, `user_profile_configs` |
| 日志与验证码 | `error_logs`, `login_logs`, `page_views`, `verification_codes` |

## 通用字段

除特别说明外，继承 `BaseModel` 的表都包含以下通用字段：

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `id` | Integer | 主键，自增 | 数据库内部主键，用于表内唯一定位记录。 |
| `uid` | String(64) | 非空，索引，默认 UUID | 跨端同步或业务引用使用的稳定唯一标识。注意：部分同步子表通过 `*_uid` 关联父记录的 `uid`，不是数据库外键。 |
| `create_date_time` | DateTime | 默认当前 UTC 时间 | 记录创建时间。 |
| `update_date_time` | DateTime | 可空 | 记录最后更新时间。 |
| `is_deleted` | Boolean | 非空，默认 `false` | 软删除标记。大部分业务查询都会过滤 `is_deleted=false`。 |

继承 `BaseSyncModel` 的同步表额外包含：

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `server_update_time` | DateTime | 可空 | 服务端最后接收/更新该同步记录的时间，用于增量同步排序和冲突判断。 |
| `user_code` | String(50) | 可空，索引 | 记录归属账号标识，来自 JWT 中的用户编码。账号删除时会迁移隔离该字符串作用域。 |
| `version` | Integer | 默认 `0` | 客户端数据版本。上传时仅当客户端版本大于服务端版本才更新。 |

继承 `RootSyncModel` 的同步根表额外包含：

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `data_status` | Integer | 默认 `0` | 客户端业务数据状态，由移动端/桌面端同步上报，服务端透传保存。 |
| `sync_status` | Integer | 默认 `0` | 客户端同步状态，由客户端维护，服务端用于记录同步过程状态。 |

继承 `DataBasePacketModel` 的数据包表额外包含：

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `decimal_places` | Integer | 默认 `0` | 数值小数位数，用于还原显示精度。 |
| `value` | Float | 默认 `0.0` | 采集或巡检数据包的数值。 |

## ER 图

### 核心业务 ER 图

```mermaid
erDiagram
    users ||--o{ user_roles : has
    roles ||--o{ user_roles : grants
    roles ||--o{ role_menus : grants
    menus ||--o{ role_menus : contains

    users ||--o{ device_bindings : binds
    devices ||--o{ device_bindings : bound_to
    devices ||--o| device_stream_meta : stream_meta
    devices ||--o{ relay_ingress_records : receives
    devices ||--o{ monitor_measurement_sessions : measures
    users ||--o{ monitor_measurement_sessions : starts
    monitor_measurement_sessions ||--o{ measurement_data : contains
    devices ||--o{ measurement_data : produces
    monitor_measurement_sessions ||--o{ relay_ingress_records : raw_packets

    users ||--o{ device_share_invitations : sends
    users ||--o{ device_share_invitations : receives
    devices ||--o{ device_share_invitations : shared

    users ||--o| user_memberships : current_membership
    devices ||--o| device_memberships : current_activation
    users ||--o{ membership_records : activation_history
    devices ||--o{ membership_records : device_activation_history
    activation_card_categories ||--o{ activation_cards : contains
    activation_cards ||--o{ membership_records : activates
    billing_orders ||--o{ membership_records : activates
    payment_accounts ||--o{ billing_orders : receives
    activation_card_categories ||--o{ billing_orders : plan_snapshot
```

### 同步数据软关联图

同步数据域主要通过 `uid` 字符串建立软关联。数据库没有声明外键，原因是客户端离线数据需要先生成 `uid`，服务端按 `uid` 幂等 upsert。

```mermaid
erDiagram
    data_collection_records ||--o{ data_collection_packets : "uid -> data_collection_record_uid"
    raw_data_collection_records ||--o{ raw_data_collection_packets : "uid -> raw_data_collection_record_uid"
    data_inspection_records ||--o{ data_inspection_points : "uid -> data_inspection_record_uid"
    data_inspection_points ||--o{ data_inspection_packets : "uid -> data_inspection_point_uid"
    users ||..o{ data_collection_records : "login/user_code"
    users ||..o{ raw_data_collection_records : "login/user_code"
    users ||..o{ data_inspection_records : "login/user_code"
    users ||..o{ data_quota_stats : "id/user_code"
```

## 表结构明细

### 1. `users`

用户账号表，保存后台和客户端账号基础信息。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `login_name` | String(64) | 非空，唯一 | 登录名。用户删除时会被改写成 `__deleted_{id}_{随机串}`，用于释放原登录名。 |
| `original_login_name` | String(64) | 可空，索引 | 软删除前的原登录名，用于审计、展示和恢复。 |
| `deleted_at` | DateTime | 可空 | 用户被软删除的时间。 |
| `real_name` | String(50) | 非空 | 真实姓名或显示名称。 |
| `email` | String(100) | 非空 | 邮箱，用于注册、找回密码、验证码等。 |
| `password` | String(255) | 非空 | 密码哈希值。启动时会迁移 MySQL 字段长度到 255。 |
| `status` | SmallInteger | 默认 `2` | 账号状态：`1` 未激活，`2` 已激活，`3` 已禁用。若 `is_deleted=true` 展示为已删除。 |
| `mark` | String(200) | 可空 | 备注。 |

关系：一名用户可拥有多个 `user_roles`、`device_bindings`、`monitor_measurement_sessions`、`membership_records`、`billing_orders` 等记录。

### 2. `roles`

角色表。继承通用字段。启动种子数据会确保 `id=1` 管理员、`id=2` 普通用户存在。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `name` | String(50) | 非空 | 角色名称，如管理员、普通用户。 |
| `description` | String(200) | 可空 | 角色说明。 |

关系：通过 `user_roles` 关联用户，通过 `role_menus` 关联菜单/按钮权限。

### 3. `user_roles`

用户角色关联表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | Integer | 非空，外键 `users.id` | 关联用户。 |
| `role_id` | Integer | 非空，外键 `roles.id` | 关联角色。 |

关系：`users` 与 `roles` 的多对多中间表。当前未声明唯一约束，业务层应避免重复绑定。

### 4. `menus`

后台菜单/权限点表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `parent_id` | Integer | 默认 `0` | 父菜单 ID。`0` 表示顶级节点。代码中未声明自引用外键。 |
| `type` | SmallInteger | 默认 `0` | 节点类型：`0` 模块，`1` 菜单，`2` 按钮。 |
| `name` | String(100) | 非空 | 菜单或权限点名称。 |
| `url` | String(200) | 可空 | 菜单访问地址或按钮权限标识。 |
| `order` | Integer | 默认 `0` | 排序值。 |

关系：通过 `role_menus` 分配给角色。

### 5. `role_menus`

角色菜单关联表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `role_id` | Integer | 非空，外键 `roles.id` | 关联角色。 |
| `menu_id` | Integer | 非空，外键 `menus.id` | 关联菜单或按钮权限。 |

关系：`roles` 与 `menus` 的多对多中间表。

### 6. `devices`

设备主表，统一保存中转设备、手工设备、本地同步设备等。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `source_type` | String(20) | 非空，索引 | 设备来源类型。代码注释包含 `relay/manual/direct`，监控看板本地同步还使用 `local`。 |
| `business_device_id` | String(64) | 非空，唯一，索引 | 跨移动端、WPF、服务端看板使用的稳定业务设备 ID。 |
| `hardware_id` | String(100) | 可空，索引 | 硬件不可变标识，如 IMEI、SN、模块 ID；手工设备可为空。 |
| `name` | String(120) | 非空 | 设备显示名称。 |
| `description` | String(255) | 可空 | 设备描述。 |
| `is_manual_created` | Boolean | 非空，默认 `false` | 是否为人工创建设备。 |
| `is_active` | Boolean | 非空，默认 `true` | 设备是否启用。 |
| `local_device_id` | String(64) | 可空，唯一，索引 | 客户端本地设备唯一 ID，防止 WPF/本地设备同步重复创建。 |
| `connection_type` | String(20) | 可空，索引 | 本地连接类型，如串口、蓝牙；用于区分同步配置数量限制策略。 |

关系：一台设备可绑定多个用户，可拥有一条流元数据、多条原始接入记录、多条测量数据和多条激活记录。

### 7. `device_bindings`

用户与设备绑定/授权表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | Integer | 非空，索引，外键 `users.id` | 被绑定的用户。 |
| `device_id` | Integer | 非空，索引，外键 `devices.id` | 被绑定的设备。 |
| `binding_source` | String(20) | 非空，默认 `manual` | 绑定来源：中转、手动、本地直连等。 |
| `is_owner` | Boolean | 非空，默认 `true` | 是否设备主用户。设备激活要求主用户权限。 |
| `can_view` | Boolean | 非空，默认 `true` | 是否可查看设备。 |
| `can_measure` | Boolean | 非空，默认 `true` | 是否可发起测量。 |
| `can_delete` | Boolean | 非空，默认 `false` | 是否可删除/解绑设备。 |
| `can_download` | Boolean | 非空，默认 `true` | 是否可下载设备数据或报告。 |
| `expires_at` | DateTime | 可空 | 分享或授权过期时间。为空表示不过期。 |

关系：`users` 与 `devices` 的授权关系表。

### 8. `device_stream_meta`

设备数据流元数据表，保存每台设备的流 ID 和数据统计摘要。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `device_id` | Integer | 非空，唯一，索引，外键 `devices.id` | 关联设备，一台设备最多一条流元数据。 |
| `stream_id` | String(64) | 非空，唯一，索引 | 服务端分配的数据流 ID。 |
| `first_data_time` | DateTime | 可空 | 首次接收数据时间。 |
| `last_data_time` | DateTime | 可空 | 最近一次接收数据时间，用于看板在线状态判断。 |
| `total_packets` | BigInteger | 非空，默认 `0` | 累计收到的数据包数量。 |

关系：与 `devices` 为一对一关系。

### 9. `relay_ingress_records`

中转设备接入原始包记录表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `device_id` | Integer | 可空，索引，外键 `devices.id` | 解析后匹配到的设备。解析失败或未绑定时可为空。 |
| `session_id` | Integer | 可空，索引，外键 `monitor_measurement_sessions.id` | 该原始包所属测量会话。 |
| `hardware_id` | String(100) | 非空，索引 | 上传原始包的硬件标识。 |
| `payload_hex` | Text | 非空 | 原始载荷十六进制字符串。 |
| `recv_time` | DateTime | 非空，索引，默认当前 UTC 时间 | 服务端接收时间。 |
| `parse_ok` | Boolean | 非空，默认 `true` | 解析是否成功。 |
| `parse_message` | String(255) | 可空 | 解析错误或提示信息。 |

关系：可关联 `devices` 和 `monitor_measurement_sessions`，并与 `measurement_data.raw_packet_hex` 在业务上对应。

### 10. `device_share_invitations`

设备分享邀请表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `device_id` | Integer | 非空，索引，外键 `devices.id` | 被分享设备。 |
| `from_user_id` | Integer | 非空，索引，外键 `users.id` | 发起分享的用户。 |
| `to_user_id` | Integer | 非空，索引，外键 `users.id` | 接收分享的用户。 |
| `status` | String(20) | 非空，索引，默认 `pending` | 邀请状态：`pending` 待处理，`accepted` 已接受，`rejected` 已拒绝，`cancelled` 已取消。 |

关系：接受邀请后通常会生成对应的 `device_bindings` 授权记录。

### 11. `monitor_measurement_sessions`

监控看板测量会话表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `device_id` | Integer | 非空，索引，外键 `devices.id` | 测量所属设备。 |
| `user_id` | Integer | 非空，索引，外键 `users.id` | 发起测量的用户。 |
| `source_type` | String(20) | 非空，索引，默认 `relay` | 测量来源，如中转设备。 |
| `report_name` | String(120) | 可空 | 保存后的报告名称。 |
| `status` | String(20) | 非空，索引，默认 `running` | 会话状态：`running` 运行中，`paused` 暂停，`ended` 结束，`saved` 已保存，`discarded` 已丢弃。 |
| `started_at` | DateTime | 非空，索引，默认当前 UTC 时间 | 会话开始时间。 |
| `paused_at` | DateTime | 可空 | 暂停时间。 |
| `ended_at` | DateTime | 可空 | 结束时间。 |
| `saved_at` | DateTime | 可空 | 保存为报告的时间。 |
| `packet_count` | Integer | 非空，默认 `0` | 会话内数据包数量。 |
| `min_value` | Float | 可空 | 会话内最小值。 |
| `max_value` | Float | 可空 | 会话内最大值。 |
| `avg_value` | Float | 可空 | 会话内平均值。 |

关系：一条会话包含多条 `measurement_data` 和可选多条 `relay_ingress_records`。

### 12. `measurement_data`

监控看板解析后的测量数据表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `device_id` | Integer | 可空，索引，外键 `devices.id` | 关联设备。历史或异常数据可为空。 |
| `session_id` | Integer | 可空，索引，外键 `monitor_measurement_sessions.id` | 所属测量会话。 |
| `business_device_id` | String(64) | 非空，索引 | 业务设备 ID，冗余保存，便于跨端查询和历史追溯。 |
| `device_code` | Integer | 可空 | 协议中的测量设备/表计代码。 |
| `unit_code` | Integer | 可空 | 协议中的单位代码。 |
| `unit_name` | String(200) | 可空 | 单位名称。 |
| `value` | Float | 非空，默认 `0.0` | 解析后的数值。 |
| `show_value` | String(50) | 可空 | 前端展示用格式化数值。 |
| `decimal_places` | Integer | 默认 `0` | 小数位数。 |
| `measured_at` | DateTime | 非空，索引，默认当前 UTC 时间 | 数据测量或服务端接收时间。 |
| `source` | String(20) | 非空，默认 `relay` | 数据来源，如中转设备、本地同步等。 |
| `raw_packet_hex` | String(100) | 可空 | 对应原始包十六进制摘要/内容。 |

关系：属于一台 `devices`，也可属于一个 `monitor_measurement_sessions`。

### 13. `data_collection_records`

本地采集记录根表。继承通用字段、同步字段和根同步字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `mt_code` | Integer | 可空 | 采集配置或测点代码。 |
| `mt_name` | String(200) | 可空 | 采集配置或测点名称。 |
| `show_name` | String(200) | 可空 | 客户端展示名称。 |

关系：通过 `uid` 软关联 `data_collection_packets.data_collection_record_uid`，一条采集记录可包含多个采集包。

### 14. `data_collection_packets`

本地采集数据包表。继承通用字段、同步字段和数据包字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `data_collection_record_uid` | String(64) | 可空，索引 | 父采集记录的 `uid`。软关联，不是数据库外键。 |
| `unite_code` | Integer | 可空 | 单位代码。字段名沿用客户端 `UniteCode`。 |
| `unite_name` | String(200) | 可空 | 单位名称。字段名沿用客户端 `UniteName`。 |

关系：属于 `data_collection_records` 的一个数据包。

### 15. `raw_data_collection_records`

原始采集记录根表，保存未解析或原始数据采集任务。继承通用字段、同步字段和根同步字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `show_name` | String(200) | 可空 | 原始采集记录展示名称。 |

关系：通过 `uid` 软关联 `raw_data_collection_packets.raw_data_collection_record_uid`。

### 16. `raw_data_collection_packets`

原始采集数据包表。继承通用字段、同步字段和数据包字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `raw_data` | LargeBinary(16MB) | 可空 | 原始二进制数据。MySQL 下设计为可容纳较大 BLOB，避免 64KB 限制。 |
| `raw_data_collection_record_uid` | String(64) | 可空，索引 | 父原始采集记录的 `uid`。软关联，不是数据库外键。 |

关系：属于 `raw_data_collection_records` 的一个原始数据包。

### 17. `data_inspection_records`

巡检记录根表。继承通用字段、同步字段和根同步字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `photo` | LargeBinary(16MB) | 可空 | 巡检照片。上传接口限制最大 16MB。 |
| `inspection_time` | DateTime | 可空 | 巡检发生时间。 |
| `location` | String(500) | 可空 | 巡检地点。 |
| `inspection_person` | String(100) | 可空 | 巡检人员。 |
| `inspection_name` | String(200) | 可空 | 巡检任务或报告名称。 |
| `inspection_mark` | String(500) | 可空 | 巡检备注。 |

关系：通过 `uid` 软关联 `data_inspection_points.data_inspection_record_uid`。

### 18. `data_inspection_points`

巡检点位表。继承通用字段和同步字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `mt_code` | Integer | 可空 | 点位对应采集配置/表计代码。 |
| `mt_name` | String(200) | 可空 | 点位对应采集配置/表计名称。 |
| `unite_code` | Integer | 可空 | 单位代码。 |
| `unite_name` | String(200) | 可空 | 单位名称。 |
| `data_inspection_record_uid` | String(64) | 可空，索引 | 父巡检记录的 `uid`。软关联，不是数据库外键。 |
| `point_name` | String(200) | 可空 | 巡检点名称。 |
| `point_mark` | String(500) | 可空 | 巡检点备注。 |
| `point_order` | Integer | 可空 | 巡检点排序。 |
| `show_name` | String(200) | 可空 | 客户端展示名称。 |

关系：通过 `uid` 软关联 `data_inspection_packets.data_inspection_point_uid`。

### 19. `data_inspection_packets`

巡检点位数据包表。继承通用字段、同步字段和数据包字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `data_inspection_point_uid` | String(64) | 可空，索引 | 父巡检点位的 `uid`。软关联，不是数据库外键。 |

关系：属于 `data_inspection_points` 的一个数据包。

### 20. `sync_logs`

同步日志表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `sync_time` | DateTime | 可空 | 同步发生时间。 |
| `sync_type` | String(20) | 可空 | 同步类型，如上传、下载。 |
| `table_name` | String(100) | 可空 | 同步业务表名或客户端模型名。 |
| `user_name` | String(50) | 可空 | 发起同步的用户标识。 |
| `device_id` | String(100) | 可空 | 客户端设备 ID。注意这里是字符串日志字段，不是外键。 |
| `record_count` | Integer | 默认 `0` | 本次同步涉及记录数。 |
| `status` | String(20) | 可空 | 同步结果状态，如成功、部分成功、失败。 |
| `error_message` | Text | 可空 | 错误信息。 |
| `duration_ms` | BigInteger | 默认 `0` | 同步耗时，毫秒。 |
| `details` | Text | 可空 | 扩展详情，通常可存 JSON 文本。 |

关系：日志表，无数据库外键。

### 21. `data_quota_stats`

数据量限制统计表，用于上传前快速判断用户某类配置是否超额。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_code` | String(50) | 非空，索引 | 用户编码/登录作用域。 |
| `user_id` | Integer | 可空，索引，外键 `users.id` | 关联用户 ID。 |
| `scope` | String(40) | 非空，索引 | 限制范围，如本地采集、巡检。 |
| `config_key` | String(120) | 非空，索引 | 配置维度键，如测点代码、展示名或记录 `uid`。 |
| `config_label` | String(200) | 可空 | 配置显示名。 |
| `record_count` | BigInteger | 非空，默认 `0` | 当前统计记录数。 |
| `limit_count` | BigInteger | 非空，默认 `0` | 当前允许上限。 |
| `usage_ratio` | Float | 非空，默认 `0.0` | 使用比例，通常为 `record_count / limit_count`。 |
| `is_blocked` | Boolean | 非空，索引，默认 `false` | 是否已达到限制并阻止继续写入。 |
| `last_calculated_at` | DateTime | 可空，索引 | 最近一次统计计算时间。 |

约束：`user_code + scope + config_key` 唯一。

### 22. `payment_accounts`

管理员配置的收款账户/支付商户参数表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `channel` | String(20) | 非空 | 支付渠道：`wechat` 微信，`alipay` 支付宝。 |
| `account_name` | String(100) | 非空 | 收款人或商户名称。 |
| `account_number` | String(100) | 可空 | 收款账号、手机号或其他账户编号。 |
| `qr_code_url` | String(500) | 可空 | 历史兼容字段，旧版收款码 URL；自动到账逻辑不再主要依赖它。 |
| `merchant_id` | String(64) | 可空 | 商户号。微信为 `mchid`，支付宝可存 `seller_id`。 |
| `app_id` | String(64) | 可空 | 支付平台应用 ID。 |
| `notify_url` | String(500) | 可空 | 支付回调地址。 |
| `gateway_url` | String(500) | 可空 | 支付网关地址，支付宝可配置。 |
| `cert_serial_no` | String(64) | 可空 | 微信商户证书序列号。 |
| `api_v3_key` | String(64) | 可空 | 微信 APIv3 密钥。迁移逻辑会加密历史明文，密文以 `enc:v1:` 开头。 |
| `merchant_private_key_pem` | Text | 可空 | 商户私钥 PEM。迁移逻辑会加密历史明文。 |
| `platform_public_key_pem` | Text | 可空 | 平台公钥或证书 PEM。 |
| `note` | String(500) | 可空 | 备注。 |
| `is_active` | Boolean | 非空，默认 `true` | 是否启用该收款配置。 |

关系：一条收款账户可对应多条 `billing_orders`。

### 23. `membership_plans`

会员套餐表。继承通用字段。当前代码中支付下单主要使用 `activation_card_categories` 作为套餐快照，`membership_plans` 保留为会员套餐配置模型。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `name` | String(100) | 非空 | 套餐名称，如月卡、年卡。 |
| `amount_yuan` | Numeric(10,2) | 非空 | 套餐金额，单位元。 |
| `duration_days` | Integer | 非空 | 激活天数。 |
| `description` | String(500) | 可空 | 套餐说明。 |
| `sort_order` | Integer | 默认 `0` | 展示排序。 |
| `is_active` | Boolean | 非空，默认 `true` | 是否启用。 |

关系：当前模型未声明外键。

### 24. `activation_card_categories`

激活卡类别/套餐类别表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `name` | String(100) | 非空 | 类别名称。 |
| `duration_value` | Integer | 非空，默认 `30` | 时长数值。 |
| `duration_unit` | String(10) | 非空，默认 `day` | 时长单位：`day`、`month`、`year`。 |
| `duration_days` | Integer | 非空，默认 `30` | 折算后的天数，兼容历史逻辑。 |
| `price_yuan` | Numeric(10,2) | 非空，默认 `0` | 售价，单位元。 |
| `sort_order` | Integer | 默认 `0` | 排序值。 |
| `is_active` | Boolean | 非空，默认 `true` | 是否启用。 |
| `description` | String(500) | 可空 | 类别说明。 |

关系：一类激活卡可生成多张 `activation_cards`，也可作为 `billing_orders.plan_category_id` 的支付套餐快照来源。

### 25. `activation_cards`

激活卡表。服务器只保存 SHA-256 哈希，不保存明文卡号。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `category_id` | Integer | 非空，索引，外键 `activation_card_categories.id` | 所属激活卡类别。 |
| `code_hash` | String(64) | 非空，唯一，索引 | 明文卡号标准化后 SHA-256 哈希。 |
| `batch_tag` | String(50) | 可空，索引 | 批量生成卡时的批次标识。 |
| `card_name_snapshot` | String(100) | 可空 | 发卡时类别名称快照，避免后续类别改名影响历史。 |
| `duration_value_snapshot` | Integer | 可空 | 发卡时时长数值快照。 |
| `duration_unit_snapshot` | String(10) | 可空 | 发卡时时长单位快照。 |
| `duration_days_snapshot` | Integer | 可空 | 发卡时折算天数快照。 |
| `price_yuan_snapshot` | Numeric(10,2) | 可空 | 发卡时价格快照。 |
| `is_used` | Boolean | 非空，默认 `false` | 是否已被使用。 |
| `is_disabled` | Boolean | 非空，默认 `false` | 是否已禁用。 |
| `disabled_at` | DateTime | 可空 | 禁用时间。 |
| `disabled_by_user_id` | Integer | 可空，外键 `users.id` | 执行禁用操作的管理员。 |
| `disabled_reason` | String(255) | 可空 | 禁用原因。 |
| `used_by_user_id` | Integer | 可空，外键 `users.id` | 使用该卡的用户。 |
| `used_by_device_id` | Integer | 可空，外键 `devices.id` | 该卡激活到的设备。 |
| `used_at` | DateTime | 可空 | 使用时间。 |

关系：使用后通常会生成 `membership_records`，并延长 `device_memberships` 或历史用户会员状态。

### 26. `activation_codes`

旧版激活码表。继承通用字段。与新版哈希激活卡 `activation_cards` 并存，通常用于兼容简单激活码模式。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `code` | String(64) | 非空，唯一，索引 | 明文激活码。 |
| `plan` | String(50) | 非空，默认 `base` | 套餐标识。 |
| `duration_days` | Integer | 非空，默认 `30` | 激活天数。 |
| `is_used` | Boolean | 非空，默认 `false` | 是否已使用。 |
| `used_by_user_id` | Integer | 可空，外键 `users.id` | 使用用户。 |
| `used_at` | DateTime | 可空 | 使用时间。 |

关系：关联使用用户；与新版会员记录没有强制外键关系。

### 27. `billing_orders`

在线支付订单表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | Integer | 非空，索引，外键 `users.id` | 下单用户。 |
| `order_no` | String(64) | 非空，唯一，索引 | 服务端订单号。 |
| `channel` | String(20) | 非空 | 支付渠道：微信或支付宝。 |
| `payment_account_id` | Integer | 可空，索引，外键 `payment_accounts.id` | 使用的收款账户配置。 |
| `plan_category_id` | Integer | 可空，索引，外键 `activation_card_categories.id` | 购买的套餐/激活卡类别。 |
| `duration_days_snapshot` | Integer | 非空，默认 `0` | 下单时套餐激活天数快照。 |
| `subject` | String(120) | 非空 | 订单标题。 |
| `amount_cent` | Integer | 非空，默认 `0` | 应付金额，单位分。 |
| `status` | String(20) | 非空，默认 `created` | 订单状态，如已创建、已支付等。 |
| `order_expire_at` | DateTime | 可空 | 订单过期时间。 |
| `paid_at` | DateTime | 可空 | 支付完成时间。 |
| `paid_amount_cent` | Integer | 可空 | 实付金额，单位分。 |
| `external_trade_no` | String(120) | 可空 | 支付平台交易号。 |
| `notify_raw` | Text | 可空 | 支付回调原始报文。 |

关系：支付成功后可生成 `membership_records.ref_order_id` 激活记录。

### 28. `membership_records`

会员/设备激活历史记录表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | Integer | 非空，索引，外键 `users.id` | 被激活或执行激活的用户。 |
| `device_id` | Integer | 可空，索引，外键 `devices.id` | 被激活设备。为空时兼容用户级会员记录。 |
| `activation_type` | String(20) | 非空，默认 `card` | 激活类型：`card` 激活卡，`payment` 在线支付，`free_grant` 免费激活，`admin_grant` 管理员授予。 |
| `duration_days` | Integer | 非空 | 本次增加的天数。 |
| `start_date` | DateTime | 非空 | 本次激活起算时间。若当前仍有效，从现有到期时间续期。 |
| `end_date` | DateTime | 非空 | 本次激活后的到期时间。 |
| `ref_card_id` | Integer | 可空，外键 `activation_cards.id` | 来源激活卡。 |
| `ref_order_id` | Integer | 可空，外键 `billing_orders.id` | 来源支付订单。 |
| `operator_id` | Integer | 可空，外键 `users.id` | 管理员手动授予时的操作者。 |
| `note` | String(500) | 可空 | 备注。历史自动绑定赠送记录使用特定备注并会被迁移逻辑撤销。 |

索引：`device_id + is_deleted + id` 组合索引用于设备激活记录分页。

### 29. `device_memberships`

设备当前激活状态表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `device_id` | Integer | 非空，唯一，索引，外键 `devices.id` | 关联设备，一台设备最多一条当前激活状态。 |
| `expire_at` | DateTime | 可空 | 设备激活到期时间。为空表示从未激活或已撤销。 |

关系：`membership_records` 保存历史流水，`device_memberships` 保存当前快速判断状态。

### 30. `user_memberships`

用户当前会员状态表。继承通用字段。当前设备看板以设备级激活为主，该表用于兼容或上传权限快速校验。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | Integer | 非空，唯一，索引，外键 `users.id` | 关联用户，一名用户最多一条当前会员状态。 |
| `expire_at` | DateTime | 可空 | 用户会员到期时间。为空表示从未激活。 |

关系：与 `users` 一对一。

### 31. `card_activation_attempts`

激活卡尝试审计表，用于防暴力破解。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | Integer | 可空，索引 | 尝试激活的用户 ID。未声明外键，便于保留匿名或异常请求。 |
| `ip` | String(64) | 可空，索引 | 请求来源 IP。 |
| `card_hash_prefix` | String(16) | 可空，索引 | 卡号哈希前缀，用于审计和限流，不暴露完整哈希。 |
| `success` | Boolean | 非空，索引，默认 `false` | 是否激活成功。 |
| `reason` | String(80) | 可空 | 失败或处理原因。 |

关系：安全审计表，无强制外键。

### 32. `payment_notify_events`

支付回调事件表，用于幂等、防重放和审计。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `channel` | String(20) | 非空，索引 | 支付渠道。 |
| `event_id` | String(128) | 非空，唯一，索引 | 回调事件唯一 ID，用于幂等处理。 |
| `order_no` | String(64) | 可空，索引 | 服务端订单号。 |
| `external_trade_no` | String(120) | 可空 | 支付平台交易号。 |
| `source_ip` | String(64) | 可空 | 回调来源 IP。 |
| `success` | Boolean | 非空，索引，默认 `false` | 回调处理是否成功。 |
| `message` | String(255) | 可空 | 处理结果说明。 |

关系：通过 `order_no` 业务关联 `billing_orders.order_no`，数据库未声明外键。

### 33. `payment_notify_ip_blocks`

支付回调 IP 临时封禁表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `channel` | String(20) | 非空，索引 | 支付渠道。 |
| `ip` | String(64) | 非空，索引 | 被封禁 IP。 |
| `block_until` | DateTime | 非空，索引 | 封禁截止时间。 |
| `fail_count_window` | Integer | 非空，默认 `0` | 当前统计窗口内失败次数。 |
| `reason` | String(255) | 可空 | 封禁原因。 |

关系：安全控制表，无外键。

### 34. `languages`

语言包发布表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `code` | String(20) | 可空 | 语言代码，如 `zh_CN`、`en_US`。 |
| `name` | String(100) | 可空 | 语言包名称。 |
| `version` | String(20) | 可空 | 语言包版本号。 |
| `file_md5` | String(64) | 可空 | 文件 MD5，用于客户端判断是否需要更新。 |
| `file_name` | String(200) | 可空 | 文件名。 |
| `file_path` | String(500) | 可空 | 服务端文件路径。 |
| `is_published` | Boolean | 非空，索引，默认 `true` | 是否发布给客户端。 |
| `published_at` | DateTime | 可空 | 发布时间。 |
| `published_by_user_id` | Integer | 可空，外键 `users.id` | 发布操作用户。 |

关系：可关联发布人 `users`。

### 35. `setting_configs`

配置包发布表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `code` | String(50) | 可空 | 配置包代码。 |
| `name` | String(100) | 可空 | 配置包名称。 |
| `version` | String(20) | 可空 | 配置包版本号。 |
| `file_md5` | String(64) | 可空 | 文件 MD5。 |
| `file_name` | String(200) | 可空 | 文件名。 |
| `file_path` | String(500) | 可空 | 服务端文件路径。 |
| `is_published` | Boolean | 非空，索引，默认 `true` | 是否发布。 |
| `published_at` | DateTime | 可空 | 发布时间。 |
| `published_by_user_id` | Integer | 可空，外键 `users.id` | 发布操作用户。 |

关系：可关联发布人 `users`。

### 36. `apps`

客户端应用版本配置表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `client_app_id` | String(100) | 可空 | 客户端应用 ID。 |
| `name` | String(100) | 可空 | 应用名称。 |
| `app_min_version` | Integer | 默认 `0` | 最低可用版本号，用于强制升级或兼容检查。 |

关系：独立配置表，无外键。

### 37. `system_configs`

系统键值配置表。该表未继承 `BaseModel`，只包含下列字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `id` | Integer | 主键，自增 | 配置记录 ID。 |
| `category` | String(50) | 非空，索引 | 配置分类，如 `activation_settings`。 |
| `key` | String(100) | 非空 | 配置键，如 `activation_code_enabled`。 |
| `value` | Text | 可空 | 配置值，字符串保存。 |
| `description` | String(500) | 可空 | 配置说明。 |

约束：`category + key` 唯一。

### 38. `user_profile_configs`

用户个人中心配置表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | Integer | 非空，唯一，索引，外键 `users.id` | 关联用户，一人一份配置。 |
| `config_json` | Text | 可空 | 用户个人配置 JSON，例如个人中心设置、跨设备同步的偏好项。 |

关系：与 `users` 一对一。

### 39. `error_logs`

客户端或服务端错误日志附件记录表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `file_name` | String(500) | 可空 | 上传的错误日志文件名。 |
| `file_path` | String(1000) | 可空 | 文件存储路径。 |
| `file_size` | BigInteger | 默认 `0` | 文件大小，字节。 |
| `remark` | String(2000) | 可空 | 上传备注。 |
| `upload_time` | DateTime | 默认当前时间 | 上传时间。 |
| `is_processed` | Boolean | 默认 `false` | 是否已处理。 |
| `processed_time` | DateTime | 可空 | 处理时间。 |
| `processed_remark` | String(2000) | 可空 | 处理备注。 |

关系：日志附件表，无外键。

### 40. `login_logs`

登录日志表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | String(50) | 可空 | 登录用户 ID 的日志字符串。不是外键。 |
| `login_name` | String(50) | 可空 | 登录名。 |
| `ip` | String(50) | 可空 | 登录 IP。 |
| `mac` | String(50) | 可空 | 客户端 MAC 地址。 |

关系：审计日志表，无外键。

### 41. `page_views`

页面访问日志表。继承通用字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `user_id` | String(50) | 可空 | 访问用户 ID 的日志字符串。不是外键。 |
| `login_name` | String(50) | 可空 | 访问用户登录名。 |
| `url` | String(500) | 可空 | 访问 URL。 |
| `ip` | String(50) | 可空 | 访问 IP。 |

关系：访问审计表，无外键。

### 42. `verification_codes`

邮箱验证码表。该表未继承 `BaseModel`，只包含下列字段。

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `id` | Integer | 主键，自增 | 验证码记录 ID。 |
| `email` | String(100) | 非空，索引 | 接收验证码的邮箱。 |
| `code` | String(10) | 非空 | 验证码。 |
| `created_at` | DateTime | 默认当前 UTC 时间 | 创建时间。 |
| `expires_at` | DateTime | 非空 | 过期时间。 |
| `used` | Boolean | 默认 `false` | 是否已使用。 |

关系：独立验证码表，无外键。

## 重要关系说明

| 关系 | 类型 | 说明 |
| --- | --- | --- |
| `users` -> `user_roles` -> `roles` | 多对多 | 用户角色授权。管理员判断使用 `role_id=1` 且 `is_deleted=false`。 |
| `roles` -> `role_menus` -> `menus` | 多对多 | 角色拥有菜单/按钮权限。 |
| `users` -> `device_bindings` -> `devices` | 多对多 | 用户与设备绑定，同时记录查看、测量、删除、下载权限。 |
| `devices` -> `device_stream_meta` | 一对一 | 设备数据流摘要，`device_id` 唯一。 |
| `devices` -> `monitor_measurement_sessions` -> `measurement_data` | 一对多 | 设备测量会话及解析后的数据点。 |
| `monitor_measurement_sessions` -> `relay_ingress_records` | 一对多 | 会话内收到的原始中转数据包。 |
| `devices` -> `device_memberships` | 一对一 | 设备当前激活状态。 |
| `devices` -> `membership_records` | 一对多 | 设备激活历史流水。 |
| `activation_card_categories` -> `activation_cards` | 一对多 | 激活卡分类批量生成卡。 |
| `activation_cards` -> `membership_records` | 一对多 | 卡密激活生成激活历史。 |
| `billing_orders` -> `membership_records` | 一对多 | 支付成功生成激活历史。 |
| `payment_accounts` -> `billing_orders` | 一对多 | 一个商户收款配置可产生多笔订单。 |
| `users` -> `user_profile_configs` | 一对一 | 用户个人配置。 |
| `users` -> `user_memberships` | 一对一 | 用户当前会员状态。 |
| `languages/setting_configs` -> `users` | 多对一 | 发布人关联。 |

## 同步数据的特殊设计

1. 同步表用 `uid` 作为跨端主键，`id` 只作为服务端数据库主键。
2. 上传接口按 `uid` 幂等写入；当客户端 `Version` 大于服务端 `version` 时才更新。
3. 采集/巡检父子关系使用 `*_uid` 字符串软关联，不使用数据库外键，便于客户端离线先生成完整对象树。
4. `user_code` 是同步数据归属隔离字段，不一定等于 `users.id`；删除账号时服务端会迁移相关字符串作用域，避免新账号复用登录名后读到旧数据。
5. 大文件字段包括 `data_inspection_records.photo` 和 `raw_data_collection_packets.raw_data`，模型按 16MB 设计，接口也对巡检照片做 16MB 限制。

## 约束与索引摘录

| 表 | 约束/索引 | 用途 |
| --- | --- | --- |
| `users` | `login_name` 唯一，`original_login_name` 索引 | 登录唯一、删除/恢复追溯。 |
| `devices` | `business_device_id` 唯一，`local_device_id` 唯一，`hardware_id` 索引 | 防止设备重复创建，支持按硬件标识查找。 |
| `device_stream_meta` | `device_id` 唯一，`stream_id` 唯一 | 保证设备与流一对一。 |
| `device_memberships` | `device_id` 唯一 | 保证设备当前状态一对一。 |
| `user_memberships` | `user_id` 唯一 | 保证用户当前状态一对一。 |
| `user_profile_configs` | `user_id` 唯一 | 保证用户配置一对一。 |
| `activation_cards` | `code_hash` 唯一 | 卡密唯一且不保存明文。 |
| `activation_codes` | `code` 唯一 | 旧版激活码唯一。 |
| `billing_orders` | `order_no` 唯一 | 订单幂等。 |
| `payment_notify_events` | `event_id` 唯一 | 支付回调防重放。 |
| `system_configs` | `category + key` 唯一 | 同分类配置键唯一。 |
| `data_quota_stats` | `user_code + scope + config_key` 唯一 | 同一用户同一配置维度只保留一条统计。 |
| `membership_records` | `device_id + is_deleted + id` 索引 | 设备激活记录分页查询。 |

## 数据生命周期建议

1. 软删除优先：多数业务表有 `is_deleted`，删除时应设置软删除和 `update_date_time`，避免破坏历史审计。
2. 支付和激活流水不可随意硬删：`billing_orders`、`payment_notify_events`、`membership_records` 是审计链路，应通过状态或软删除处理异常。
3. 同步数据清理要按 `user_code` 和软关联树一起处理：删除根记录时，应同步处理对应 packet/point 数据，避免孤儿数据影响下载和配额统计。
4. 设备删除需考虑关联表：`device_bindings`、`device_stream_meta`、`measurement_data`、`relay_ingress_records`、`device_memberships`、`membership_records` 都可能引用设备。
5. 密钥字段已支持加密迁移：`payment_accounts.api_v3_key`、`merchant_private_key_pem` 不应再保存明文。
