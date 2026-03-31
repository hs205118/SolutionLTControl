# 删除记录同步功能实现文档

## 概述
实现了一个完整的删除记录跟踪和同步系统，用于记录和同步所有被删除的数据记录。

## 实现的功能

### 1. 数据模型层

#### `DataDeletedRecordEntity` (data_deleted_record_entity.dart)
- 继承自 `RootSyncEntity`
- 核心字段：
  - `recordUid`: 被删除记录的 UID
  - `tableName`: 被删除记录所属的表名
  - `userCode`: 用户代码
  - `syncStatus`: 同步状态（0=未同步，1=已同步）
  
### 2. 数据库访问层

#### `DataDeletedRecordDaoMixin` (data_deleted_record_dao.dart)
提供了完整的删除记录数据库操作：

**写入操作：**
- `insertDeletedRecord()`: 插入单条删除记录
- `batchInsertDeletedRecords()`: 批量插入删除记录

**读取操作：**
- `getUnsyncedDeletedRecordsPaged()`: 分页获取未同步的删除记录

**同步操作：**
- `batchMarkDeletedRecordsAsSynced()`: 批量标记删除记录为已同步
- `applyServerDeletions()`: 应用从服务器下载的删除记录

**统计与清理：**
- `getDeletedRecordStats()`: 获取删除记录统计信息
- `cleanSyncedDeletedRecords()`: 清理已同步的旧删除记录

#### 数据库表结构 (database_table_helper.dart)
```sql
CREATE TABLE DataDeletedRecord(
  uid TEXT PRIMARY KEY,
  createDateTime TEXT,
  updateDateTime TEXT,
  isDeleted INTEGER DEFAULT 0,
  version INTEGER DEFAULT 0,
  userCode TEXT,
  dataStatus INTEGER DEFAULT 0,
  syncStatus INTEGER DEFAULT 0,
  recordUid TEXT,      -- 被删除记录的UID
  tableName TEXT       -- 被删除记录的表名
)
```

**索引：**
- `idx_deleted_record_sync`: 同步状态索引
- `idx_deleted_record_user`: 用户代码索引
- `idx_deleted_record_table`: 表名索引
- `idx_deleted_record_uid`: 记录UID索引

### 3. 现有删除方法的改进

#### `data_collection_dao.dart`
- `deleteDataCollectionRecord()`: 添加 `userCode` 参数，删除时自动记录到 `DataDeletedRecord` 表
- `deleteDataCollectionRecords()`: 批量删除时自动记录

#### `data_inspection_dao.dart`
- `deleteDataInspectionRecord()`: 添加 `userCode` 参数，删除时自动记录
- `deleteDataInspectionRecords()`: 批量删除时自动记录

**使用示例：**
```dart
// 删除单条记录（会自动记录到删除表）
await db.deleteDataCollectionRecord(uid, userCode: currentUserCode);

// 批量删除记录（会自动记录到删除表）
await db.deleteDataCollectionRecords(uids, userCode: currentUserCode);
```

### 4. API 客户端层

#### `api_client_http.dart`
新增接口：

**上传接口：**
```dart
Future<UploadResponse> uploadDeletedRecords(List<DataDeletedRecordEntity> records)
```
- 端点：`/api/dataSync/deletedRecords/upload`
- 上传本地删除记录到服务器

**下载接口：**
```dart
Future<PagedResponse<DataDeletedRecordEntity>> downloadDeletedRecords({String? lastSyncTime})
```
- 端点：`/api/dataSync/deletedRecords/download`
- 从服务器下载删除记录

### 5. 同步服务层

#### `sync_service.dart`
实现了完整的删除记录同步逻辑：

**核心方法：**

1. **`_syncDeletions()`**: 主同步方法
   - 调用上传和下载两个子流程
   - 在 `performSync()` 的同步流程中被调用

2. **`_uploadDeletedRecords()`**: 上传本地删除记录
   - 使用优化的分页上传机制
   - 自动重试和失败处理
   - 上传成功后标记为已同步

3. **`_downloadAndApplyDeletions()`**: 下载并应用服务器删除记录
   - 增量下载（基于最后同步时间）
   - 将下载的删除记录应用到本地（标记相应记录为已删除）
   - 更新同步版本信息

## 工作流程

### 删除记录的完整流程

```
┌─────────────────────────────────────────────────────────────────┐
│                         用户删除操作                              │
└────────────────────────────┬────────────────────────────────────┘
                             │
                             ▼
┌─────────────────────────────────────────────────────────────────┐
│  1. 标记记录为已删除 (isDeleted = 1)                             │
│  2. 插入删除记录到 DataDeletedRecord 表                          │
│     - recordUid: 被删除记录的UID                                 │
│     - tableName: 被删除记录的表名                                │
│     - syncStatus: 0 (未同步)                                     │
└────────────────────────────┬────────────────────────────────────┘
                             │
                             ▼
┌─────────────────────────────────────────────────────────────────┐
│                    定时或手动触发同步                             │
└────────────────────────────┬────────────────────────────────────┘
                             │
                ┌────────────┴────────────┐
                │                         │
                ▼                         ▼
┌──────────────────────────┐   ┌──────────────────────────┐
│   上传删除记录到服务器     │   │  从服务器下载删除记录      │
│                          │   │                          │
│ 1. 查询未同步的删除记录   │   │ 1. 增量下载删除记录       │
│ 2. 分批上传到服务器       │   │ 2. 应用到本地数据库       │
│ 3. 标记为已同步           │   │    (标记相应记录已删除)   │
│ 4. 更新同步版本           │   │ 3. 更新同步版本           │
└──────────────────────────┘   └──────────────────────────┘
```

### 同步时序

```
客户端A                    服务器                    客户端B
   │                         │                         │
   │ 1. 删除记录              │                         │
   │    - 标记 isDeleted=1    │                         │
   │    - 插入删除记录表      │                         │
   │                         │                         │
   │ 2. 上传删除记录 ────────>│                         │
   │                         │                         │
   │                         │ 3. 存储删除记录         │
   │                         │                         │
   │                         │<──────── 4. 下载删除记录 │
   │                         │                         │
   │                         │                         │ 5. 应用删除
   │                         │                         │    - 标记本地记录已删除
```

## 使用指南

### 1. 删除数据时记录删除操作

```dart
// 确保在删除时传入 userCode
await _db.deleteDataCollectionRecord(recordUid, userCode: _userProvider.userCode);

// 或批量删除
await _db.deleteDataCollectionRecords(recordUids, userCode: _userProvider.userCode);
```

### 2. 同步会自动处理

删除记录的同步已集成到 `SyncService.performSync()` 中，会在常规同步流程的最后阶段执行。

### 3. 查看删除记录统计

```dart
final stats = await _db.getDeletedRecordStats(_userProvider.userCode);
print('未同步的删除记录: ${stats['unsynced']}');
print('已同步的删除记录: ${stats['synced']}');
```

### 4. 清理旧的删除记录

```dart
// 清理30天前已同步的删除记录
final cleanedCount = await _db.cleanSyncedDeletedRecords(daysToKeep: 30);
print('已清理 $cleanedCount 条旧删除记录');
```

## 服务器端需要实现的接口

### 1. 上传删除记录接口
```
POST /api/dataSync/deletedRecords/upload
Content-Type: application/json

Request Body:
{
  "Records": [
    {
      "Uid": "uuid",
      "RecordUid": "被删除记录的UID",
      "TableName": "DataCollectionRecord",
      "UserCode": "用户代码",
      "CreateDateTime": "2025-12-17T10:00:00",
      "UpdateDateTime": "2025-12-17T10:00:00",
      "SyncStatus": 0,
      "Version": 1
    }
  ],
  "DeviceId": "设备ID"
}

Response:
{
  "Success": true,
  "Message": "上传成功",
  "SuccessRecordUIds": ["uid1", "uid2"],
  "FailedRecordUIds": []
}
```

### 2. 下载删除记录接口
```
POST /api/dataSync/deletedRecords/download
Content-Type: application/json

Request Body:
{
  "LastSyncTime": "2025-12-17T09:00:00",  // 可选
  "UserCode": "用户代码",
  "DeviceId": "设备ID"
}

Response:
{
  "Success": true,
  "Message": "下载成功",
  "Data": {
    "Records": [
      {
        "Uid": "uuid",
        "RecordUid": "被删除记录的UID",
        "TableName": "DataCollectionRecord",
        "UserCode": "用户代码",
        "CreateDateTime": "2025-12-17T10:00:00",
        "UpdateDateTime": "2025-12-17T10:00:00"
      }
    ],
    "TotalCount": 10,
    "Page": 0,
    "PageSize": 50,
    "HasMore": false
  }
}
```

## 注意事项

1. **数据库版本升级**：
   - 数据库表已在 `database_table_helper.dart` 中定义
   - 如果是现有数据库，需要在 `_onUpgrade()` 方法中添加创建 `DataDeletedRecord` 表的迁移脚本

2. **删除操作必须传入 userCode**：
   - 现有调用删除方法的代码需要更新，添加 `userCode` 参数
   - 如果不传 `userCode`，删除操作仍会执行，但不会记录到删除表

3. **性能考虑**：
   - 删除记录表会随时间增长，建议定期清理已同步的旧记录
   - 可以设置定时任务，清理超过30天的已同步删除记录

4. **服务器端实现**：
   - 服务器端需要实现对应的上传和下载接口
   - 服务器端需要维护删除记录的历史
   - 建议服务器端也定期清理旧的删除记录

## 测试建议

1. **单元测试**：
   - 测试删除记录的插入
   - 测试分页查询未同步记录
   - 测试批量标记为已同步

2. **集成测试**：
   - 测试完整的删除-上传-下载-应用流程
   - 测试多设备同步场景
   - 测试网络异常情况下的重试机制

3. **性能测试**：
   - 测试大量删除记录的上传性能
   - 测试长时间运行后的数据库性能

## 后续优化建议

1. **批量优化**：可以考虑在一次同步周期内合并相同 `recordUid` 的多次删除记录

2. **冲突解决**：如果服务器端的删除时间晚于本地的更新时间，需要决定是否覆盖本地数据

3. **软删除策略**：考虑实现回收站功能，允许用户恢复最近删除的记录

4. **统计与监控**：添加删除记录的统计面板，方便用户查看删除历史
