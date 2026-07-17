# 数据同步 API 文档

> **文档状态**：当前有效  
> **评审日期**：2026-07-17  
> **适用范围**：LTControlServerPy  
> **整理说明**：从服务端子目录迁入，后续以路由索引和测试为准。  

> Base URL: `/api/dataSync`
> 认证: 所有接口需要 JWT Token，通过 `Authorization: Bearer <token>` 传递
> 最后更新: 2026-04-16

---

## 概述

数据同步模块支持三大类数据的上传和下载：
1. **DataCollection** (数据采集) — Record + Packets (二级结构)
2. **RawDataCollection** (原始数据采集) — Record + Packets (二级结构，Packets含LargeBinary原始数据)
3. **DataInspection** (巡检采集) — Record + Points + Packets (三级结构，Record含LargeBinary照片)

### 通用规则
- 所有请求/响应字段名使用 **PascalCase** (如 `UId`, `Version`, `CreateDateTime`)
- 日期格式: ISO 8601 (`2026-04-16T10:00:00` 或 `2026-04-16T10:00:00.000Z`)
- 冲突解决: **Version字段比较**，客户端Version > 服务端Version才会更新
- 删除: 逻辑删除 (`IsDeleted=true`)，物理数据不删除

---

## 1. 采集数据上传

**POST** `/collection/upload`

### 请求
```json
{
  "Records": [
    {
      "UId": "uuid-string",
      "Version": 1,
      "CreateDateTime": "2026-04-16T10:00:00",
      "UpdateDateTime": "2026-04-16T10:00:00",
      "IsDeleted": false,
      "DataStatus": 1,
      "SyncStatus": 0,
      "DecimalPlaces": 2,
      "MtCode": 1,
      "MtName": "仪表名称",
      "ShowName": "显示名称",
      "Packets": [
        {
          "UId": "packet-uuid",
          "Version": 1,
          "CreateDateTime": "2026-04-16T10:00:00",
          "UpdateDateTime": "2026-04-16T10:00:00",
          "IsDeleted": false,
          "Value": "12.34",
          "DecimalPlaces": 2,
          "UniteCode": 1,
          "UniteName": "单位"
        }
      ]
    }
  ],
  "DeviceId": "device-id"
}
```

### 响应
```json
{
  "Success": true,
  "NewCount": 1,
  "UpdatedCount": 0,
  "SkippedCount": 0,
  "ErrorCount": 0,
  "TotalCount": 1,
  "ServerTime": "2026-04-16T10:00:00+00:00",
  "Message": "OK",
  "SuccessRecordUIds": [{"UId": "uuid", "Version": 1, "Message": ""}],
  "FailedRecordUIds": []
}
```

### 同步逻辑
- 按 `UId` 查找已有记录
- 不存在 → 插入 (`new`)
- 存在且 `client.Version > server.Version` → 更新 (`updated`)
- 存在且 `client.Version <= server.Version` → 跳过 (`skipped`)
- 每条Record及其Packets在一个事务内提交

---

## 2. 原始数据采集上传

**POST** `/rawCollection/upload`

与采集数据上传相同的请求/响应格式。

### 特殊字段
| 字段 | 类型 | 说明 |
|------|------|------|
| RawData | string (base64) | 原始二进制数据，base64编码，最大16MB |

### 注意事项
- `RawData` 使用 MySQL LONGBLOB 存储 (2026-04-16修复: 原BLOB最大64KB)
- 大数据建议分批上传，每批不超过10条Records

---

## 3. 巡检数据上传

**POST** `/inspection/upload`

### 请求 (三级嵌套结构)
```json
{
  "Records": [
    {
      "UId": "record-uuid",
      "Version": 1,
      "CreateDateTime": "2026-04-16T10:00:00",
      "UpdateDateTime": "2026-04-16T10:00:00",
      "IsDeleted": false,
      "DataStatus": 1,
      "SyncStatus": 0,
      "DecimalPlaces": 2,
      "Photo": "<base64-encoded-jpeg>",
      "InspectionTime": "2026-04-16T10:00:00",
      "Location": "位置信息",
      "InspectionPerson": "巡检人",
      "InspectionName": "巡检名称",
      "InspectionMark": "备注",
      "Points": [
        {
          "UId": "point-uuid",
          "Version": 1,
          "CreateDateTime": "2026-04-16T10:00:00",
          "UpdateDateTime": "2026-04-16T10:00:00",
          "IsDeleted": false,
          "MtCode": 1,
          "MtName": "仪表名称",
          "UniteCode": 1,
          "UniteName": "单位",
          "PointName": "测点名称",
          "PointMark": "测点备注",
          "PointOrder": 1,
          "ShowName": "显示名称",
          "Packets": [
            {
              "UId": "packet-uuid",
              "Version": 1,
              "CreateDateTime": "2026-04-16T10:00:00",
              "UpdateDateTime": "2026-04-16T10:00:00",
              "IsDeleted": false,
              "Value": "12.34",
              "DecimalPlaces": 2
            }
          ]
        }
      ]
    }
  ],
  "DeviceId": "device-id"
}
```

### 响应
同采集数据上传格式，额外包含 Points 和 Packets 的处理计数 (在日志中体现)。

### 特殊处理
- `Photo` 字段: base64编码的JPEG图片，最大16MB (LONGBLOB)
- 三级嵌套: Record → Points → Packets，每条Record所有层级在一个事务内提交
- 使用 `no_autoflush` 防止大Photo数据在子记录查询时被过早flush (2026-04-16修复)

---

## 4. 删除记录上传

**POST** `/deletedRecords/upload`

### 请求
```json
{
  "Records": [
    {
      "TableName": "DataCollectionRecord",
      "RecordUid": "uuid-to-delete"
    }
  ],
  "DeviceId": "device-id"
}
```

### 字段说明
| 字段 | 说明 |
|------|------|
| TableName | 可选。表名: `DataCollectionRecord`, `DataCollectionPacket`, `RawDataCollectionRecord`, `RawDataCollectionPacket`, `DataInspectionRecord`, `DataInspectionPoint`, `DataInspectionPacket` |
| RecordUid / UId | 要删除的记录UId |

### 逻辑
- 如果指定了 `TableName`，只在对应表中查找
- 如果未指定 `TableName`，遍历所有表查找
- 找到后设置 `is_deleted = True` (逻辑删除)
- 未找到也视为成功 (幂等)

---

## 5-11. 数据下载

所有下载接口使用相同的请求/响应格式。

### 通用请求
```json
{
  "LastSyncTime": "2026-04-16T10:00:00",
  "UserName": "user_code",
  "PageSize": 100
}
```

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| LastSyncTime | string (datetime) | null | 增量同步时间点，返回此时间之后更新的数据 |
| UserName / userCode | string | JWT中的user_code | 用户标识 |
| PageSize | int | 100 (最大500) | 每页数量 |

### 通用响应
```json
{
  "Success": true,
  "TotalCount": 50,
  "Data": [ { "UId": "...", "Version": 1, ... } ],
  "ServerTime": "2026-04-16T10:00:00+00:00",
  "LastRecordTime": "2026-04-16T09:50:00",
  "HasMore": true,
  "Message": "OK"
}
```

| 字段 | 说明 |
|------|------|
| TotalCount | 该用户未删除数据的总数 |
| Data | 本页数据列表 (PascalCase字段名) |
| LastRecordTime | 本页最后一条记录的 server_update_time，用于下次增量请求 |
| HasMore | 是否还有更多数据 |

### 下载端点列表

| # | 端点 | 数据表 |
|---|------|--------|
| 5 | `POST /collectionRecords/download` | DataCollectionRecord |
| 6 | `POST /collectionPackets/download` | DataCollectionPacket |
| 7 | `POST /rawCollectionRecords/download` | RawDataCollectionRecord |
| 8 | `POST /rawCollectionPackets/download` | RawDataCollectionPacket |
| 9 | `POST /inspectionRecords/download` | DataInspectionRecord |
| 10 | `POST /inspectionPoints/download` | DataInspectionPoint |
| 11 | `POST /inspectionPackets/download` | DataInspectionPacket |

### 注意事项
- 下载 Photo (DataInspectionRecord) 和 RawData (RawDataCollectionPacket) 时会返回 base64 编码，响应体可能很大
- PageSize 上限 500 (2026-04-16限制)，防止含二进制数据时响应过大
- 按 `server_update_time` 升序排列，客户端应使用 `LastRecordTime` 进行增量同步

---

## 12. 删除记录下载

**POST** `/deletedRecords/download`

当前为存根实现，始终返回空数据：
```json
{ "Success": true, "TotalCount": 0, "Data": [], "HasMore": false }
```

---

## 13. 获取已删除ID列表

**POST** `/getDeletedIds`

### 请求
```json
{
  "userCode": "user_code",
  "Page": 0,
  "PageSize": 100
}
```

### 响应
```json
{
  "success": true,
  "message": "OK",
  "data": {
    "uids": ["uid1", "uid2"],
    "totalCount": 50,
    "page": 0,
    "pageSize": 100,
    "hasMore": false
  }
}
```

遍历所有数据表，返回 `is_deleted=true` 的记录的 UId 列表。

---

## 14. 通知删除

**POST** `/notifyDeletions`

### 请求
```json
{
  "Uids": ["uid1", "uid2"],
  "userCode": "user_code"
}
```

### 响应
```json
{ "Success": true, "Message": "OK" }
```

将指定 UId 的记录在所有表中标记为 `is_deleted=true`。

---

## 2026-04-16 修复记录

1. **LONGBLOB修复**: `photo` (DataInspectionRecord) 和 `raw_data` (RawDataCollectionPacket) 从 BLOB (64KB) 改为 LONGBLOB (16MB)，解决大照片和大原始数据上传失败
2. **no_autoflush**: 上传时使用 `no_autoflush` 防止SQLAlchemy在插入子记录前过早flush父记录
3. **PageSize上限**: 下载接口限制 PageSize 最大500
4. **根日志修复**: 修复模块级logger输出丢失问题
5. **错误处理增强**: notifyDeletions添加try-catch和事务回滚
