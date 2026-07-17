# LTControlServerPy 功能与接口文档

> **文档状态**：历史归档  
> **评审日期**：2026-07-17  
> **适用范围**：项目文档  
> **整理说明**：从原 doc 目录迁入。  

## 一、系统概述

LTControlServerPy 是一个基于 Flask 的后端管理系统，为 solutionltcontrol 手机端应用提供数据同步、用户认证、配置管理等服务，同时提供 Web 管理后台。

---

## 二、角色权限

### 管理员

| 功能模块 | 功能 |
|---------|------|
| 用户管理 | 添加、修改、禁用/启用、查询用户 |
| 配置管理 - 隐私升级 | 一键升级隐私政策版本号 |
| 配置管理 - 语言管理 | 上传/下载语言包 JSON 文件 |
| 配置管理 - 配置管理 | 上传/下载配置 JSON 文件 |
| 密码管理 | 修改自己的密码 |
| 日志文件 | 查看/下载/标记处理日志文件 |
| 用户数据 - 采集记录 | 查询所有用户的采集数据，支持导出 |
| 用户数据 - 巡检记录 | 查询所有用户的巡检数据，支持导出 |

### 普通用户

| 功能模块 | 功能 |
|---------|------|
| 密码管理 | 修改自己的密码 |
| 用户数据 - 采集记录 | 查询自己的采集数据，支持导出 |
| 用户数据 - 巡检记录 | 查询自己的巡检数据，支持导出 |

---

## 三、管理后台页面

| 页面路径 | 说明 |
|---------|------|
| `/login` | 管理员登录 |
| `/` | 控制面板首页 |
| `/users` | 用户管理 |
| `/privacy_config` | 隐私升级 |
| `/languages` | 语言管理 |
| `/configs` | 配置管理 |
| `/error_logs` | 日志文件 |
| `/change_password` | 修改密码 |
| `/collection_records` | 采集记录 |
| `/inspection_records` | 巡检记录 |
| `/Welcome/Privacy?lang=zh` | 隐私政策页面（手机端 WebView 加载） |

---

## 四、手机端 API 接口

### 4.1 认证接口

#### POST /api/auth/login

用户登录，获取 JWT Token。

**请求：**
```json
{
    "UserCode": "用户名",
    "UserPwd": "密码"
}
```

**响应：**
```json
{
    "Success": true,
    "Message": "登录成功",
    "UserName": "用户姓名",
    "Token": "eyJhbGciOi..."
}
```

---

#### POST /api/auth/register

用户注册。

**请求：**
```json
{
    "UserCode": "用户名",
    "UserName": "姓名",
    "Email": "邮箱",
    "UserPwd": "密码"
}
```

**响应：**
```json
{
    "Success": true,
    "Message": "注册成功"
}
```

---

#### GET /api/auth/authToken

验证 JWT Token 是否有效。

**请求头：** `Authorization: Bearer {token}`

**响应：**
```json
{
    "Success": true,
    "UserCode": "用户名",
    "UserName": "姓名",
    "UserId": "1"
}
```

---

### 4.2 数据同步接口

所有数据同步接口需要 JWT Token 认证：`Authorization: Bearer {token}`

#### POST /api/dataSync/collection/upload

上传采集数据记录。

**请求：**
```json
{
    "Records": [
        {
            "UId": "唯一ID",
            "Version": 1,
            "CreateDateTime": "2025-01-15T10:00:00",
            "MtCode": 1,
            "MtName": "材料名称",
            "ShowName": "设备名称",
            "DataStatus": 0,
            "SyncStatus": 0,
            "Packets": [
                {
                    "UId": "包唯一ID",
                    "Version": 1,
                    "DataCollectionRecordUId": "记录UId",
                    "UniteCode": 1,
                    "UniteName": "mm",
                    "Value": 3.14,
                    "DecimalPlaces": 2
                }
            ]
        }
    ],
    "DeviceId": "设备ID"
}
```

**响应：**
```json
{
    "Success": true,
    "NewCount": 1,
    "UpdatedCount": 0,
    "SkippedCount": 0,
    "ErrorCount": 0,
    "TotalCount": 1,
    "ServerTime": "2025-01-15T10:00:00Z",
    "SuccessRecordUIds": [{"UId": "xxx", "Version": 1, "Message": ""}],
    "FailedRecordUIds": []
}
```

---

#### POST /api/dataSync/rawCollection/upload

上传原始采集数据。格式同采集数据，Packets 中可包含 `RawData`（Base64 编码）。

---

#### POST /api/dataSync/inspection/upload

上传巡检数据（三级结构：Record → Points → Packets）。

**请求（Record 结构）：**
```json
{
    "UId": "xxx",
    "InspectionName": "巡检名称",
    "InspectionTime": "2025-01-15T10:00:00",
    "InspectionPerson": "巡检人",
    "Location": "地点",
    "InspectionMark": "备注",
    "Points": [
        {
            "UId": "pt-xxx",
            "PointName": "测点1",
            "MtName": "温度",
            "UniteName": "℃",
            "Packets": [
                {"UId": "pkt-xxx", "Value": 25.5, "DecimalPlaces": 1}
            ]
        }
    ]
}
```

---

#### POST /api/dataSync/deletedRecords/upload

上传删除记录（软删除）。

**请求：**
```json
{
    "Records": [{"UId": "xxx", "TableName": "DataCollectionRecord", "RecordUid": "record-uid"}],
    "DeviceId": "d1"
}
```

---

#### POST /api/dataSync/{type}/download

下载数据记录。可用的 type：
- `collectionRecords` - 采集记录
- `collectionPackets` - 采集数据包
- `rawCollectionRecords` - 原始采集记录
- `rawCollectionPackets` - 原始采集数据包
- `inspectionRecords` - 巡检记录
- `inspectionPoints` - 巡检测点
- `inspectionPackets` - 巡检数据包
- `deletedRecords` - 已删除记录

**请求：**
```json
{
    "LastSyncTime": "2025-01-01T00:00:00",
    "Page": 0,
    "PageSize": 100,
    "userCode": "用户名",
    "DeviceId": "设备ID"
}
```

**响应：**
```json
{
    "Success": true,
    "TotalCount": 10,
    "Data": [...],
    "ServerTime": "...",
    "LastRecordTime": "...",
    "HasMore": false
}
```

---

#### POST /api/dataSync/getDeletedIds

获取已删除记录的 UID 列表。

**请求：**
```json
{
    "userCode": "用户名",
    "Page": 0,
    "PageSize": 100
}
```

---

#### POST /api/dataSync/notifyDeletions

通知服务器删除指定记录。

**请求：**
```json
{
    "Uids": ["uid1", "uid2"],
    "userCode": "用户名"
}
```

---

### 4.3 语言包接口

#### GET /api/languages/getLanguages

获取所有语言包列表。无需认证。

**响应：**
```json
{
    "success": true,
    "data": [
        {"Id": 1, "UId": "xxx", "Code": "zh", "Name": "中文", "Version": "1.0", "FileName": "zh.json"}
    ]
}
```

#### GET /api/languages/download/{uId}

下载指定语言包的 JSON 内容。无需认证。

---

### 4.4 配置接口

#### GET /api/settingConfig/version

获取配置版本号（同隐私版本）。

#### GET /api/settingConfig/getConfigs

获取所有配置文件列表。

#### GET /api/settingConfig/download/{uId}

下载指定配置文件。

---

### 4.5 隐私政策接口

#### GET /api/privacy/version

获取隐私政策版本号。

**响应：**
```json
{
    "Success": true,
    "Version": "1.0.1"
}
```

---

### 4.6 服务器验证接口

#### GET /api/verifyServer/verify

检查服务器是否可用。

**响应：**
```json
{
    "success": true,
    "message": "VerifyPass"
}
```

---

### 4.7 错误日志接口

#### POST /api/errorLog/upload

上传错误日志文件（Multipart）。

**请求：**
- Content-Type: `multipart/form-data`
- 字段：`file`（文件）、`remark`（备注）、`fileName`（文件名）

**响应：**
```json
{
    "Success": true,
    "Message": "Upload successful"
}
```

---

### 4.8 用户信息接口

#### GET /api/user/profile

获取当前用户信息。需要 JWT Token。

**响应：**
```json
{
    "UserId": 1,
    "UserName": "用户姓名"
}
```

---

## 五、管理后台 API

以下接口需要管理后台登录 Session。

### 5.1 用户管理

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/admin/users?page=1&per_page=20&keyword=` | 分页查询用户 |
| POST | `/api/admin/users` | 添加用户 |
| PUT | `/api/admin/users/{id}` | 修改用户 |
| POST | `/api/admin/users/{id}/disable` | 禁用用户 |
| POST | `/api/admin/users/{id}/enable` | 启用用户 |
| GET | `/api/admin/users/all` | 获取所有激活用户 |

### 5.2 密码管理

| 方法 | 路径 | 说明 |
|------|------|------|
| POST | `/api/admin/change_password` | 修改密码 |

### 5.3 隐私升级

| 方法 | 路径 | 说明 |
|------|------|------|
| POST | `/api/admin/privacy/upgrade` | 执行隐私升级 |

### 5.4 语言管理

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/admin/languages?page=1&keyword=` | 语言列表 |
| POST | `/api/admin/languages/upload` | 上传语言文件 |
| GET | `/api/admin/languages/download/{uid}` | 下载语言文件 |

### 5.5 配置管理

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/admin/configs?page=1&keyword=` | 配置列表 |
| POST | `/api/admin/configs/upload` | 上传配置文件 |
| GET | `/api/admin/configs/download/{uid}` | 下载配置文件 |

### 5.6 日志文件

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/admin/error_logs?page=1&status=` | 日志列表 |
| GET | `/api/admin/error_logs/{id}/download` | 下载日志文件 |
| POST | `/api/admin/error_logs/{id}/process` | 标记为已处理 |
| POST | `/api/admin/error_logs/{id}/unprocess` | 标记为未处理 |

### 5.7 采集记录

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/admin/collection_records?page=1&user_code=&start_time=&end_time=&keyword=` | 采集记录列表 |
| GET | `/api/admin/collection_records/export?...` | 导出采集记录 CSV |

### 5.8 巡检记录

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/admin/inspection_records?page=1&user_code=&start_time=&end_time=&keyword=` | 巡检记录列表 |
| GET | `/api/admin/inspection_records/export?...` | 导出巡检记录 CSV |

---

## 六、数据库表说明

### 核心表

| 表名 | 说明 |
|------|------|
| users | 用户表 |
| roles | 角色表（管理员、普通用户） |
| user_roles | 用户角色关联表 |
| menus | 菜单表 |
| role_menus | 角色菜单关联表 |

### 数据表

| 表名 | 说明 |
|------|------|
| data_collection_records | 采集记录 |
| data_collection_packets | 采集数据包 |
| raw_data_collection_records | 原始采集记录 |
| raw_data_collection_packets | 原始采集数据包 |
| data_inspection_records | 巡检记录 |
| data_inspection_points | 巡检测点 |
| data_inspection_packets | 巡检数据包 |

### 配置表

| 表名 | 说明 |
|------|------|
| languages | 语言包 |
| setting_configs | 系统配置（含隐私版本号） |
| apps | 应用信息 |

### 日志表

| 表名 | 说明 |
|------|------|
| error_logs | 错误日志 |
| login_logs | 登录日志 |
| page_views | 页面访问日志 |
| sync_logs | 数据同步日志 |

---

## 七、认证机制

### JWT Token 认证（手机端 API）

- 算法：HMAC-SHA256
- 有效期：60 分钟
- 请求头：`Authorization: Bearer {token}`
- Token 包含：用户ID、姓名、登录名

### Session 认证（管理后台）

- 使用 Flask-Login 管理 Session
- 基于 Cookie 的会话管理

---

## 八、文件上传格式要求

### 语言包 JSON 格式

```json
{
    "VerifyTag": "Language",
    "Code": "zh",
    "Name": "中文",
    "Version": "1.0",
    "key1": "翻译值1",
    "key2": "翻译值2"
}
```

### 配置文件 JSON 格式

```json
{
    "VerifyTag": "LTConfig",
    "Code": "config_code",
    "Name": "配置名称",
    "Version": "1.0",
    "setting1": "value1"
}
```

版本号规则：上传的新文件版本号必须大于数据库中已有的版本号。

---

## 九、数据同步协议

### 上传（Upload）

1. 客户端发送记录列表，每条记录带唯一 UId 和 Version
2. 服务端检查 UId 是否存在：
   - 不存在：插入新记录
   - 存在且客户端 Version > 服务端 Version：更新
   - 否则：跳过
3. 每条记录设置 `ServerUpdateTime`（单调递增时间戳）
4. 返回成功/失败的 UId 列表

### 下载（Download）

1. 客户端提供 `LastSyncTime`
2. 服务端返回 `ServerUpdateTime > LastSyncTime` 的记录
3. 按 `ServerUpdateTime` 排序，限制 100 条
4. `HasMore` 标志指示是否有更多数据
5. `LastRecordTime` 用于下一次请求的游标
