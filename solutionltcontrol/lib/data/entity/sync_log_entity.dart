import 'dart:ui';

import 'package:solutionltcontrol/data/entity/base_entity.dart';

/// 同步日志实体
class SyncLogEntity extends BaseEntity {
  DateTime syncTime;
  String syncType; // Upload / Download
  String tableName;
  int recordCount;
  String status; // Success / Failed / Partial
  String? errorMessage;
  String? userCode;
  String? deviceId;
  int durationMs;
  String? details;

  SyncLogEntity({
    required super.uid,
    required this.syncTime,
    required this.syncType,
    required this.tableName,
    required this.recordCount,
    required this.status,
    this.errorMessage,
    this.userCode,
    this.deviceId,
    required this.durationMs,
    this.details,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'syncTime': syncTime.toIso8601String(),
      'syncType': syncType,
      'tableName': tableName,
      'recordCount': recordCount,
      'status': status,
      'errorMessage': errorMessage,
      'userCode': userCode,
      'deviceId': deviceId,
      'durationMs': durationMs,
      'details': details,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    syncTime = parseDateTime(getMapValue(map, 'syncTime')) ?? DateTime.now();
    syncType = getMapValue(map, 'syncType');
    tableName = getMapValue(map, 'tableName');
    recordCount = parseIntFromDynamic(getMapValue(map, 'recordCount')) ?? 0;
    status = getMapValue(map, 'status');
    errorMessage = getMapValue(map, 'errorMessage');
    userCode = getMapValue(map, 'userCode');
    deviceId = getMapValue(map, 'deviceId');
    durationMs = parseIntFromDynamic(getMapValue(map, 'durationMs')) ?? 0;
    details = getMapValue(map, 'details');
  }

  factory SyncLogEntity.fromMap(Map<String, dynamic> map) {
    DateTime parseSyncTime(dynamic v) {
      if (v == null) return DateTime.now();
      if (v is DateTime) return v;
      if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    return SyncLogEntity(
      uid: (map['uid'] as String?) ?? '',
      syncTime: parseSyncTime(map['syncTime']),
      syncType: (map['syncType'] as String?) ?? '',
      tableName: (map['tableName'] as String?) ?? '',
      recordCount: (map['recordCount'] as num?)?.toInt() ?? 0,
      status: (map['status'] as String?) ?? '',
      errorMessage: map['errorMessage'] as String?,
      userCode: map['userCode'] as String?,
      deviceId: map['deviceId'] as String?,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      details: map['details'] as String?,
    );
  }

  /// 获取状态颜色
  Color getStatusColor() {
    switch (status) {
      case 'Success':
        return const Color(0xFF4CAF50);
      case 'Failed':
        return const Color(0xFFF44336);
      case 'Partial':
        return const Color(0xFFFF9800);
      default:
        return const Color(0xFF9E9E9E);
    }
  }

  /// 获取状态文本
  String getStatusText(String Function(String) translate) {
    switch (status) {
      case 'Success':
        return translate('sync_log.status.success');
      case 'Failed':
        return translate('sync_log.status.failed');
      case 'Partial':
        return translate('sync_log.status.partial');
      default:
        return translate('sync_log.status.unknown');
    }
  }

  /// 获取同步类型文本
  String getSyncTypeText(String Function(String) translate) {
    switch (syncType) {
      case 'Upload':
        return translate('sync_log.type.upload');
      case 'Download':
        return translate('sync_log.type.download');
      default:
        return syncType;
    }
  }

  /// 获取表名显示文本
  String getTableDisplayName(String Function(String) translate) {
    switch (tableName) {
      case 'DataCollectionRecord':
        return translate('sync.table.data_collection');
      case 'RawDataCollectionRecord':
        return translate('sync.table.raw_data_collection');
      case 'DataInspectionRecord':
        return translate('sync.table.inspection_record');
      case 'All':
        return translate('sync.table.all');
      default:
        return tableName;
    }
  }

  /// 格式化耗时
  String getFormattedDuration() {
    if (durationMs < 1000) {
      return '${durationMs}ms';
    } else if (durationMs < 60000) {
      return '${(durationMs / 1000).toStringAsFixed(1)}s';
    } else {
      final minutes = durationMs ~/ 60000;
      final seconds = (durationMs % 60000) / 1000;
      return '${minutes}m ${seconds.toStringAsFixed(0)}s';
    }
  }

  @override
  String toString() {
    return 'SyncLogEntity{uid: $uid, syncTime: $syncTime, syncType: $syncType, '
        'tableName: $tableName, recordCount: $recordCount, status: $status}';
  }
}

/// 同步摘要
class SyncSummary {
  final String tableName;
  final int totalCount;
  final int newCount;
  final int updatedCount;
  final int deletedCount;
  final DateTime? lastSyncTime;

  SyncSummary({
    required this.tableName,
    required this.totalCount,
    required this.newCount,
    required this.updatedCount,
    required this.deletedCount,
    this.lastSyncTime,
  });

  factory SyncSummary.fromJson(Map<String, dynamic> json) {
    return SyncSummary(
      tableName: json['tableName'] ?? json['TableName'] ?? '',
      totalCount: json['totalCount'] ?? json['TotalCount'] ?? 0,
      newCount: json['newCount'] ?? json['NewCount'] ?? 0,
      updatedCount: json['updatedCount'] ?? json['UpdatedCount'] ?? 0,
      deletedCount: json['deletedCount'] ?? json['DeletedCount'] ?? 0,
      lastSyncTime: json['lastSyncTime'] != null || json['LastSyncTime'] != null
          ? DateTime.tryParse(json['lastSyncTime'] ?? json['LastSyncTime'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'tableName': tableName,
      'totalCount': totalCount,
      'newCount': newCount,
      'updatedCount': updatedCount,
      'deletedCount': deletedCount,
      'lastSyncTime': lastSyncTime?.toIso8601String(),
    };
  }

  String getTableDisplayName(String Function(String) translate) {
    switch (tableName) {
      case 'DataCollectionRecord':
        return translate('sync.table.data_collection');
      case 'RawDataCollectionRecord':
        return translate('sync.table.raw_data_collection');
      case 'DataInspectionRecord':
        return translate('sync.table.inspection_record');
      default:
        return tableName;
    }
  }
}
