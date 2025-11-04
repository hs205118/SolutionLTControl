import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../data/entity/data_collection_classification_entity.dart';
import '../../data/entity/data_collection_packet_entity.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_inspection_classification_entity.dart';
import '../../data/entity/data_inspection_packet_entity.dart';
import '../../data/entity/data_inspection_point_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';

/// 数据库操作类 - 优化版本
///
/// 优化要点：
/// 1. 修正表名为实际创建的表名
/// 2. 添加索引以提升查询性能
/// 3. 实现数据归档机制
/// 4. 添加数据清理策略
/// 5. 优化查询逻辑
class AppDatabase {
  static final AppDatabase _instance = AppDatabase._internal();
  static Database? _database;

  factory AppDatabase() => _instance;

  AppDatabase._internal();

  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    // 初始化数据库工厂（适配不同平台）
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    Directory documentsDirectory = await getApplicationDocumentsDirectory();
    String path = join(documentsDirectory.path, 'SolutionLTControlDB.db');

    return await openDatabase(
      path,
      version: 2, // 升级版本以添加索引
      onCreate: _createTables,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _createTables(Database db, int version) async {
    // 创建数据采集分类表
    await db.execute('''
      CREATE TABLE DataCollectionClassification(
        uid TEXT PRIMARY KEY,
        createTime TEXT,
        updateTime TEXT,
        deleteFlag INTEGER DEFAULT 0,
        userId INTEGER,
        parentUId TEXT,
        name TEXT,
        "order" INTEGER DEFAULT 0
      )
    ''');

    // 创建数据采集数据包表
    await db.execute('''
      CREATE TABLE DataCollectionPacket(
        uid TEXT PRIMARY KEY,
        createTime TEXT,
        updateTime TEXT,
        deleteFlag INTEGER DEFAULT 0,
        mtCode INTEGER,
        mtName TEXT,
        uniteCode INTEGER,
        uniteName TEXT,
        decimalPlaces INTEGER,
        value REAL,
        dataCollectionRecordUId TEXT
      )
    ''');

    // 创建数据采集记录表
    await db.execute('''
      CREATE TABLE DataCollectionRecord(
        uid TEXT PRIMARY KEY,
        createTime TEXT,
        updateTime TEXT,
        deleteFlag INTEGER DEFAULT 0,
        dataCollectionClassificationUId TEXT
      )
    ''');

    // 创建数据检查分类表
    await db.execute('''
      CREATE TABLE DataInspectionClassification(
        uid TEXT PRIMARY KEY,
        createTime TEXT,
        updateTime TEXT,
        deleteFlag INTEGER DEFAULT 0,
        userId INTEGER,
        parentUId TEXT,
        name TEXT,
        "order" INTEGER DEFAULT 0
      )
    ''');

    // 创建数据检查记录表
    await db.execute('''
      CREATE TABLE DataInspectionRecord(
        uid TEXT PRIMARY KEY,
        createTime TEXT,
        updateTime TEXT,
        deleteFlag INTEGER DEFAULT 0,
        dataInsepectionClassificationUid TEXT,
        photo BLOB,
        inspectionTime TEXT,
        location TEXT,
        inspecetionPerson TEXT,
        inspecetionName TEXT,
        inspecetionMark TEXT,
        inspectionStatue INTEGER DEFAULT 0
      )
    ''');

    // 创建数据检查点表
    await db.execute('''
      CREATE TABLE DataInspectionPoint(
        uid TEXT PRIMARY KEY,
        createTime TEXT,
        updateTime TEXT,
        deleteFlag INTEGER DEFAULT 0,
        dataInspectionRecordUId TEXT,
        pointName TEXT,
        pointMark TEXT,
        pointOrder INTEGER DEFAULT 0
      )
    ''');

    // 创建数据检查数据包表
    await db.execute('''
      CREATE TABLE DataInspectionPacket(
        uid TEXT PRIMARY KEY,
        createTime TEXT,
        updateTime TEXT,
        deleteFlag INTEGER DEFAULT 0,
        mtCode INTEGER,
        mtName TEXT,
        uniteCode INTEGER,
        uniteName TEXT,
        decimalPlaces INTEGER,
        value REAL,
        dataInspectionPointUId TEXT
      )
    ''');

    // 创建索引以提升查询性能
    await _createIndexes(db);
  }

  /// 创建索引以优化查询性能
  Future<void> _createIndexes(Database db) async {
    // 数据采集记录索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_record_time 
      ON DataCollectionRecord(createTime DESC)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_record_delete 
      ON DataCollectionRecord(deleteFlag)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_record_classification 
      ON DataCollectionRecord(dataCollectionClassificationUId)
    ''');

    // 数据采集包索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_packet_record 
      ON DataCollectionPacket(dataCollectionRecordUId)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_packet_delete 
      ON DataCollectionPacket(deleteFlag)
    ''');

    // 巡检记录索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_time 
      ON DataInspectionRecord(inspectionTime DESC)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_statue 
      ON DataInspectionRecord(inspectionStatue)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_delete 
      ON DataInspectionRecord(deleteFlag)
    ''');

    // 巡检点索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_point_record 
      ON DataInspectionPoint(dataInspectionRecordUId)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_point_order 
      ON DataInspectionPoint(pointOrder ASC)
    ''');

    // 巡检包索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_packet_point 
      ON DataInspectionPacket(dataInspectionPointUId)
    ''');

    // 组合索引：用于常见的多条件查询
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_composite 
      ON DataInspectionRecord(deleteFlag, inspectionStatue, inspectionTime DESC)
    ''');
  }

  /// 数据库升级处理
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // 从版本1升级到版本2：添加索引
      await _createIndexes(db);
    }
  }

  // ==================== 通用增删改查方法 ====================

  Future<int> insert(String tableName, Map<String, dynamic> data) async {
    final db = await database;
    return await db.insert(tableName, data);
  }

  Future<List<Map<String, dynamic>>> query(
    String tableName, {
    List<String>? columns,
    String? where,
    List<dynamic>? whereArgs,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    final db = await database;
    return await db.query(
      tableName,
      where: where,
      columns: columns,
      whereArgs: whereArgs,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
  }

  Future<int> update(
    String tableName,
    Map<String, dynamic> data, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final db = await database;
    return await db.update(tableName, data, where: where, whereArgs: whereArgs);
  }

  Future<int> delete(
    String tableName, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final db = await database;
    return await db.delete(tableName, where: where, whereArgs: whereArgs);
  }

  // ==================== 数据归档与清理 ====================

  /// 归档旧数据（将超过指定天数的数据标记为已删除）
  ///
  /// [days] 保留最近多少天的数据，默认90天
  /// [hardDelete] 是否硬删除，默认false（软删除）
  Future<int> archiveOldCollectionRecords({
    int days = 90,
    bool hardDelete = false,
  }) async {
    final db = await database;
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    final cutoffTime = cutoffDate.toIso8601String();

    if (hardDelete) {
      // 硬删除：先删除关联数据，再删除记录
      final records = await db.query(
        'DataCollectionRecord',
        columns: ['uid'],
        where: 'createTime < ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [cutoffTime],
      );

      int deletedCount = 0;
      for (var record in records) {
        final uid = record['uid'] as String;

        // 删除关联的数据包
        await db.delete(
          'DataCollectionPacket',
          where: 'dataCollectionRecordUId = ?',
          whereArgs: [uid],
        );

        // 删除记录
        await db.delete(
          'DataCollectionRecord',
          where: 'uid = ?',
          whereArgs: [uid],
        );

        deletedCount++;
      }

      return deletedCount;
    } else {
      // 软删除：只标记为已删除
      return await db.update(
        'DataCollectionRecord',
        {'deleteFlag': 1, 'updateTime': DateTime.now().toIso8601String()},
        where: 'createTime < ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [cutoffTime],
      );
    }
  }

  /// 归档旧的巡检记录
  Future<int> archiveOldInspectionRecords({
    int days = 90,
    bool hardDelete = false,
  }) async {
    final db = await database;
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    final cutoffTime = cutoffDate.toIso8601String();

    if (hardDelete) {
      final records = await db.query(
        'DataInspectionRecord',
        columns: ['uid'],
        where: 'inspectionTime < ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [cutoffTime],
      );

      int deletedCount = 0;
      for (var record in records) {
        final uid = record['uid'] as String;
        await _hardDeleteInspectionRecord(uid);
        deletedCount++;
      }

      return deletedCount;
    } else {
      return await db.update(
        'DataInspectionRecord',
        {'deleteFlag': 1, 'updateTime': DateTime.now().toIso8601String()},
        where: 'inspectionTime < ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [cutoffTime],
      );
    }
  }

  /// 硬删除巡检记录及其关联数据
  Future<void> _hardDeleteInspectionRecord(String inspectionId) async {
    final db = await database;

    await db.transaction((txn) async {
      // 1. 获取所有测试点
      final testPoints = await txn.query(
        'DataInspectionPoint',
        columns: ['uid'],
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      // 2. 删除所有测试数据
      for (var point in testPoints) {
        await txn.delete(
          'DataInspectionPacket',
          where: 'dataInspectionPointUId = ?',
          whereArgs: [point['uid']],
        );
      }

      // 3. 删除所有测试点
      await txn.delete(
        'DataInspectionPoint',
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      // 4. 删除巡检记录
      await txn.delete(
        'DataInspectionRecord',
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    });
  }

  /// 清理已标记删除的数据（硬删除）
  Future<Map<String, int>> cleanDeletedData() async {
    final db = await database;
    Map<String, int> result = {};

    // 清理数据采集记录
    final collectionRecords = await db.query(
      'DataCollectionRecord',
      columns: ['uid'],
      where: 'deleteFlag = 1',
    );

    for (var record in collectionRecords) {
      await db.delete(
        'DataCollectionPacket',
        where: 'dataCollectionRecordUId = ?',
        whereArgs: [record['uid']],
      );
    }

    result['DataCollectionPacket'] = await db.delete(
      'DataCollectionPacket',
      where: 'deleteFlag = 1',
    );

    result['DataCollectionRecord'] = await db.delete(
      'DataCollectionRecord',
      where: 'deleteFlag = 1',
    );

    // 清理巡检记录
    final inspectionRecords = await db.query(
      'DataInspectionRecord',
      columns: ['uid'],
      where: 'deleteFlag = 1',
    );

    for (var record in inspectionRecords) {
      final points = await db.query(
        'DataInspectionPoint',
        columns: ['uid'],
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [record['uid']],
      );

      for (var point in points) {
        await db.delete(
          'DataInspectionPacket',
          where: 'dataInspectionPointUId = ?',
          whereArgs: [point['uid']],
        );
      }

      await db.delete(
        'DataInspectionPoint',
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [record['uid']],
      );
    }

    result['DataInspectionRecord'] = await db.delete(
      'DataInspectionRecord',
      where: 'deleteFlag = 1',
    );

    return result;
  }

  /// 获取数据库统计信息
  Future<Map<String, dynamic>> getDatabaseStats() async {
    final db = await database;
    Map<String, dynamic> stats = {};

    // 统计各表记录数
    final tables = [
      'DataCollectionRecord',
      'DataCollectionPacket',
      'DataInspectionRecord',
      'DataInspectionPoint',
      'DataInspectionPacket',
    ];

    for (var table in tables) {
      final result = await db.rawQuery('SELECT COUNT(*) as count FROM $table');
      stats['${table}_total'] = Sqflite.firstIntValue(result) ?? 0;

      final deletedResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM $table WHERE deleteFlag = 1',
      );
      stats['${table}_deleted'] = Sqflite.firstIntValue(deletedResult) ?? 0;
    }

    // 获取数据库文件大小
    try {
      Directory documentsDirectory = await getApplicationDocumentsDirectory();
      String path = join(documentsDirectory.path, 'SolutionLTControlDB.db');
      final file = File(path);
      if (await file.exists()) {
        stats['database_size_bytes'] = await file.length();
        stats['database_size_mb'] = (await file.length()) / (1024 * 1024);
      }
    } catch (e) {
      debugPrint('获取数据库大小失败: $e');
    }

    return stats;
  }

  /// 执行数据库优化（VACUUM）
  /// 注意：这个操作可能耗时较长，建议在后台执行
  Future<void> vacuumDatabase() async {
    final db = await database;
    await db.execute('VACUUM');
  }

  // ==================== 数据采集记录查询 ====================

  /// 查询数据采集记录（支持分页）
  Future<List<DataCollectionRecordEntity>> queryDataCollectionRecords({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
  }) async {
    List<String> whereConditions = [];
    List<dynamic> whereArgs = [];

    if (startTime != null) {
      whereConditions.add('createTime >= ?');
      whereArgs.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      whereConditions.add('createTime <= ?');
      whereArgs.add(endTime.toIso8601String());
    }

    if (searchKeyword != null && searchKeyword.trim().isNotEmpty) {
      whereConditions.add('dataCollectionClassificationUId LIKE ?');
      whereArgs.add('%${searchKeyword.trim()}%');
    }

    whereConditions.add('(deleteFlag IS NULL OR deleteFlag = 0)');

    final whereClause =
        whereConditions.isNotEmpty ? whereConditions.join(' AND ') : null;

    final records = await getDataCollectionRecordsPaged(
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      page: page,
      pageSize: pageSize,
    );

    // 为每条记录加载子数据
    for (var record in records) {
      record.packets = await getDataCollectionPackets(
        where:
            'dataCollectionRecordUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [record.uid],
      );
    }

    return records;
  }

  // 仅查询记录基本信息（不带 packets）
  Future<List<DataCollectionRecordEntity>> queryDataCollectionRecordsBasic({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
  }) async {
    List<String> whereConditions = [];
    List<dynamic> whereArgs = [];

    if (startTime != null) {
      whereConditions.add('createTime >= ?');
      whereArgs.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      whereConditions.add('createTime <= ?');
      whereArgs.add(endTime.toIso8601String());
    }

    if (searchKeyword != null && searchKeyword.trim().isNotEmpty) {
      whereConditions.add('dataCollectionClassificationUId LIKE ?');
      whereArgs.add('%${searchKeyword.trim()}%');
    }

    whereConditions.add('(deleteFlag IS NULL OR deleteFlag = 0)');

    final whereClause =
        whereConditions.isNotEmpty ? whereConditions.join(' AND ') : null;

    final records = await getDataCollectionRecordsPaged(
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      page: page,
      pageSize: pageSize,
    );
    return records;
  }

  /// 分页查询数据采集记录
  Future<List<DataCollectionRecordEntity>> getDataCollectionRecordsPaged({
    String? where,
    List<dynamic>? whereArgs,
    int page = 0,
    int pageSize = 20,
  }) async {
    final offset = page * pageSize;
    final maps = await query(
      'DataCollectionRecord',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'createTime DESC',
      limit: pageSize,
      offset: offset,
    );
    return maps.map((map) => DataCollectionRecordEntity.fromMap(map)).toList();
  }

  /// 获取数据采集记录总数
  Future<int> getDataCollectionRecordsCount({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    List<String> whereConditions = [];
    List<dynamic> whereArgs = [];

    if (startTime != null) {
      whereConditions.add('createTime >= ?');
      whereArgs.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      whereConditions.add('createTime <= ?');
      whereArgs.add(endTime.toIso8601String());
    }

    if (searchKeyword != null && searchKeyword.trim().isNotEmpty) {
      whereConditions.add('dataCollectionClassificationUId LIKE ?');
      whereArgs.add('%${searchKeyword.trim()}%');
    }

    whereConditions.add('(deleteFlag IS NULL OR deleteFlag = 0)');

    final whereClause =
        whereConditions.isNotEmpty ? whereConditions.join(' AND ') : null;

    final result = await query(
      'DataCollectionRecord',
      columns: ['COUNT(*) as count'],
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
    );

    return result.isNotEmpty ? result.first['count'] as int : 0;
  }

  /// 获取数据采集包数据
  Future<List<DataCollectionPacketEntity>> getDataCollectionPacketsById(
    String strId,
  ) async {
    return await getDataCollectionPackets(
      where:
          'dataCollectionRecordUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
      whereArgs: [strId],
    );
  }

  Future<List<DataCollectionPacketEntity>> getDataCollectionPackets({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataCollectionPacket',
      where: where,
      whereArgs: whereArgs,
    );
    return maps.map((map) => DataCollectionPacketEntity.fromMap(map)).toList();
  }

  // ==================== 巡检记录查询 ====================

  /// 查询巡检记录（支持分页）
  ///
  Future<List<DataInspectionRecordEntity>> queryDataInspectionRecordsBasic({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
  }) async {
    List<String> whereConditions = [];
    List<dynamic> whereArgs = [];

    if (startTime != null) {
      whereConditions.add('inspectionTime >= ?');
      whereArgs.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      whereConditions.add('inspectionTime <= ?');
      whereArgs.add(endTime.toIso8601String());
    }

    if (searchKeyword != null && searchKeyword.trim().isNotEmpty) {
      whereConditions.add(
        '(inspecetionName LIKE ? OR inspecetionPerson LIKE ? OR inspecetionMark LIKE ?)',
      );
      final keyword = '%${searchKeyword.trim()}%';
      whereArgs.addAll([keyword, keyword, keyword]);
    }

    whereConditions.add('(deleteFlag IS NULL OR deleteFlag = 0)');

    final whereClause =
        whereConditions.isNotEmpty ? whereConditions.join(' AND ') : null;

    final records = await getDataInspectionRecordsPaged(
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      page: page,
      pageSize: pageSize,
    );

    return records;
  }

  Future<List<DataInspectionRecordEntity>> queryDataInspectionRecords({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
  }) async {
    List<String> whereConditions = [];
    List<dynamic> whereArgs = [];

    if (startTime != null) {
      whereConditions.add('inspectionTime >= ?');
      whereArgs.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      whereConditions.add('inspectionTime <= ?');
      whereArgs.add(endTime.toIso8601String());
    }

    if (searchKeyword != null && searchKeyword.trim().isNotEmpty) {
      whereConditions.add(
        '(inspecetionName LIKE ? OR inspecetionPerson LIKE ? OR inspecetionMark LIKE ?)',
      );
      final keyword = '%${searchKeyword.trim()}%';
      whereArgs.addAll([keyword, keyword, keyword]);
    }

    whereConditions.add('(deleteFlag IS NULL OR deleteFlag = 0)');

    final whereClause =
        whereConditions.isNotEmpty ? whereConditions.join(' AND ') : null;

    final records = await getDataInspectionRecordsPaged(
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      page: page,
      pageSize: pageSize,
    );

    // 为每条记录加载测试点数据
    for (var record in records) {
      record.points = await getDataInspectionPoints(
        where:
            'dataInspectionRecordUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [record.uid],
      );

      // 为每个测试点加载包数据
      if (record.points != null) {
        for (var point in record.points!) {
          point.packets = await getDataInspectionPackets(
            where:
                'dataInspectionPointUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
            whereArgs: [point.uid],
          );
        }
      }
    }

    return records;
  }

  /// 分页查询巡检记录
  Future<List<DataInspectionRecordEntity>> getDataInspectionRecordsPaged({
    String? where,
    List<dynamic>? whereArgs,
    int page = 0,
    int pageSize = 20,
  }) async {
    String finalWhere = 'inspectionStatue = 1';
    List<dynamic> finalWhereArgs = [];

    if (where != null && where.isNotEmpty) {
      finalWhere = '$finalWhere AND ($where)';
      finalWhereArgs.addAll(whereArgs ?? []);
    }

    final offset = page * pageSize;
    final maps = await query(
      'DataInspectionRecord',
      where: finalWhere,
      whereArgs: finalWhereArgs,
      orderBy: 'inspectionTime DESC',
      limit: pageSize,
      offset: offset,
    );
    return maps.map((map) => DataInspectionRecordEntity.fromMap(map)).toList();
  }

  /// 获取巡检记录总数
  Future<int> getDataInspectionRecordsCount({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    List<String> whereConditions = [];
    List<dynamic> whereArgs = [];

    if (startTime != null) {
      whereConditions.add('inspectionTime >= ?');
      whereArgs.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      whereConditions.add('inspectionTime <= ?');
      whereArgs.add(endTime.toIso8601String());
    }

    if (searchKeyword != null && searchKeyword.trim().isNotEmpty) {
      whereConditions.add(
        '(inspecetionName LIKE ? OR inspecetionPerson LIKE ? OR inspecetionMark LIKE ?)',
      );
      final keyword = '%${searchKeyword.trim()}%';
      whereArgs.addAll([keyword, keyword, keyword]);
    }

    whereConditions.add('(deleteFlag IS NULL OR deleteFlag = 0)');
    whereConditions.add('inspectionStatue = 1');

    final whereClause =
        whereConditions.isNotEmpty ? whereConditions.join(' AND ') : null;

    final result = await query(
      'DataInspectionRecord',
      columns: ['COUNT(*) as count'],
      where: whereClause,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
    );

    return result.isNotEmpty ? result.first['count'] as int : 0;
  }

  /// 获取巡检测试点数据
  ///
  Future<List<DataInspectionPointEntity>> getDataInspectionPointsById(
      String strId) async {
    var vPoints = await getDataInspectionPoints(
      where:
          'dataInspectionRecordUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
      whereArgs: [strId],
    );
    for (var point in vPoints) {
      point.packets = await getDataInspectionPackets(
        where:
            'dataInspectionPointUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [point.uid],
      );
    }
    return vPoints;
  }

  Future<List<DataInspectionPointEntity>> getDataInspectionPoints({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataInspectionPoint',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'pointOrder ASC',
    );
    return maps.map((map) => DataInspectionPointEntity.fromMap(map)).toList();
  }

  /// 获取巡检包数据
  Future<List<DataInspectionPacketEntity>> getDataInspectionPackets({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataInspectionPacket',
      where: where,
      whereArgs: whereArgs,
    );
    return maps.map((map) => DataInspectionPacketEntity.fromMap(map)).toList();
  }

  // ==================== 数据采集分类相关 ====================

  Future<int> insertDataCollectionClassification(
    DataCollectionClassificationEntity entity,
  ) async {
    return await insert('DataCollectionClassification', entity.toMap());
  }

  Future<List<DataCollectionClassificationEntity>>
      getDataCollectionClassifications({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataCollectionClassification',
      where: where,
      whereArgs: whereArgs,
    );
    return maps
        .map((map) => DataCollectionClassificationEntity.fromMap(map))
        .toList();
  }

  Future<DataCollectionClassificationEntity?>
      getFirstDataCollectionClassification({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataCollectionClassification',
      where: where,
      whereArgs: whereArgs,
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return DataCollectionClassificationEntity.fromMap(maps.first);
    }
    return null;
  }

  Future<int> updateDataCollectionClassification(
    DataCollectionClassificationEntity entity,
  ) async {
    return await update(
      'DataCollectionClassification',
      entity.toMap(),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataCollectionClassification(String uid) async {
    return await delete(
      'DataCollectionClassification',
      where: 'uid = ?',
      whereArgs: [uid],
    );
  }

  // ==================== 数据采集数据包相关 ====================

  Future<int> insertDataCollectionPacket(
    DataCollectionPacketEntity entity,
  ) async {
    return await insert('DataCollectionPacket', entity.toMap());
  }

  Future<int> updateDataCollectionPacket(
    DataCollectionPacketEntity entity,
  ) async {
    return await update(
      'DataCollectionPacket',
      entity.toMap(),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataCollectionPacket(String uid) async {
    return await delete(
      'DataCollectionPacket',
      where: 'uid = ?',
      whereArgs: [uid],
    );
  }

  // ==================== 数据采集记录相关 ====================

  Future<int> insertDataCollectionRecord(
    DataCollectionRecordEntity entity,
  ) async {
    return await insert('DataCollectionRecord', entity.toMap());
  }

  Future<List<DataCollectionRecordEntity>> getDataCollectionRecords({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataCollectionRecord',
      where: where,
      whereArgs: whereArgs,
    );
    return maps.map((map) => DataCollectionRecordEntity.fromMap(map)).toList();
  }

  Future<int> updateDataCollectionRecord(
    DataCollectionRecordEntity entity,
  ) async {
    return await update(
      'DataCollectionRecord',
      entity.toMap(),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataCollectionRecord(String uid) async {
    return await delete(
      'DataCollectionRecord',
      where: 'uid = ?',
      whereArgs: [uid],
    );
  }

  /// 批量软删除数据采集记录
  Future<void> deleteDataCollectionRecords(List<String> uids) async {
    if (uids.isEmpty) return;

    final db = await database;
    final batch = db.batch();

    for (var uid in uids) {
      batch.update(
        'DataCollectionRecord',
        {'deleteFlag': 1, 'updateTime': DateTime.now().toIso8601String()},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }

    await batch.commit(noResult: true);
  }

  /// 批量软删除数据采集数据包
  Future<void> deleteDataCollectionPackets(List<String> uids) async {
    if (uids.isEmpty) return;

    final db = await database;
    final batch = db.batch();

    for (var uid in uids) {
      batch.update(
        'DataCollectionPacket',
        {'deleteFlag': 1, 'updateTime': DateTime.now().toIso8601String()},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }

    await batch.commit(noResult: true);
  }

  // ==================== 数据检查分类相关 ====================

  Future<int> insertDataInspectionClassification(
    DataInspectionClassificationEntity entity,
  ) async {
    return await insert('DataInspectionClassification', entity.toMap());
  }

  Future<List<DataInspectionClassificationEntity>>
      getDataInspectionClassifications({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataInspectionClassification',
      where: where,
      whereArgs: whereArgs,
    );
    return maps
        .map((map) => DataInspectionClassificationEntity.fromMap(map))
        .toList();
  }

  Future<DataInspectionClassificationEntity?>
      getFirstDataInspectionClassifications({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataInspectionClassification',
      where: where,
      whereArgs: whereArgs,
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return DataInspectionClassificationEntity.fromMap(maps.first);
    }
    return null;
  }

  Future<int> updateDataInspectionClassification(
    DataInspectionClassificationEntity entity,
  ) async {
    return await update(
      'DataInspectionClassification',
      entity.toMap(),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataInspectionClassification(String uid) async {
    return await delete(
      'DataInspectionClassification',
      where: 'uid = ?',
      whereArgs: [uid],
    );
  }

  // ==================== 数据检查数据包相关 ====================

  Future<int> insertDataInspectionPacket(
    DataInspectionPacketEntity entity,
  ) async {
    return await insert('DataInspectionPacket', entity.toMap());
  }

  Future<int> updateDataInspectionPacket(
    DataInspectionPacketEntity entity,
  ) async {
    return await update(
      'DataInspectionPacket',
      entity.toMap(),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataInspectionPacket(String uid) async {
    return await delete(
      'DataInspectionPacket',
      where: 'uid = ?',
      whereArgs: [uid],
    );
  }

  /// 批量软删除巡检数据包
  Future<void> deleteDataInspectionPackets(List<String> uids) async {
    if (uids.isEmpty) return;

    final db = await database;
    final batch = db.batch();

    for (var uid in uids) {
      batch.update(
        'DataInspectionPacket',
        {'deleteFlag': 1, 'updateTime': DateTime.now().toIso8601String()},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }

    await batch.commit(noResult: true);
  }

  // ==================== 数据检查点相关 ====================

  Future<int> insertDataInspectionPoint(
    DataInspectionPointEntity entity,
  ) async {
    return await insert('DataInspectionPoint', entity.toMap());
  }

  Future<int> updateDataInspectionPoint(
    DataInspectionPointEntity entity,
  ) async {
    return await update(
      'DataInspectionPoint',
      entity.toMap(),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataInspectionPoint(String uid) async {
    return await delete(
      'DataInspectionPoint',
      where: 'uid = ?',
      whereArgs: [uid],
    );
  }

  // ==================== 数据检查记录相关 ====================

  Future<int> insertDataInspectionRecord(
    DataInspectionRecordEntity entity,
  ) async {
    return await insert('DataInspectionRecord', entity.toMap());
  }

  Future<int> updateDataInspectionRecord(
    DataInspectionRecordEntity entity,
  ) async {
    return await update(
      'DataInspectionRecord',
      entity.toMap(),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<bool> updateInspectionStatus(String uid, int status) async {
    debugPrint("更新巡检记录状态: uid=$uid, status=$status");
    return await update(
          'DataInspectionRecord',
          {
            'inspectionStatue': status,
            'updateTime': DateTime.now().toIso8601String(),
          },
          where: 'uid = ?',
          whereArgs: [uid],
        ) >
        0;
  }

  Future<int> deleteDataInspectionRecord(String uid) async {
    return await delete(
      'DataInspectionRecord',
      where: 'uid = ?',
      whereArgs: [uid],
    );
  }

  /// 批量软删除巡检记录
  Future<void> deleteDataInspectionRecords(List<String> uids) async {
    if (uids.isEmpty) return;

    final db = await database;
    final batch = db.batch();

    for (var uid in uids) {
      batch.update(
        'DataInspectionRecord',
        {'deleteFlag': 1, 'updateTime': DateTime.now().toIso8601String()},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }

    await batch.commit(noResult: true);
  }

  /// 软删除巡检记录及相关数据（事务处理）
  Future<void> deleteInspectionWithTransaction(String inspectionId) async {
    final db = await database;

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      // 1. 获取所有测试点
      final testPoints = await txn.query(
        'DataInspectionPoint',
        columns: ['uid'],
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      // 2. 软删除所有测试数据
      for (var point in testPoints) {
        await txn.update(
          'DataInspectionPacket',
          {'deleteFlag': 1, 'updateTime': now},
          where: 'dataInspectionPointUId = ?',
          whereArgs: [point['uid']],
        );
      }

      // 3. 软删除所有测试点
      await txn.update(
        'DataInspectionPoint',
        {'deleteFlag': 1, 'updateTime': now},
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      // 4. 软删除巡检记录
      await txn.update(
        'DataInspectionRecord',
        {'deleteFlag': 1, 'updateTime': now},
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    });
  }

  // ==================== 巡检相关辅助方法 ====================
  /// 分页查询巡检记录（包含测试点和数据包）
  Future<List<DataInspectionRecordEntity>> queryDataInspectionRecordsPaginated({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
  }) async {
    final db = await database;

    // 构建主记录查询条件
    String whereClause = 'deleteFlag = 0';
    List<dynamic> whereArgs = [];

    if (startTime != null) {
      whereClause += ' AND inspectionTime >= ?';
      whereArgs.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      whereClause += ' AND inspectionTime <= ?';
      whereArgs.add(endTime.toIso8601String());
    }

    if (searchKeyword != null && searchKeyword.isNotEmpty) {
      whereClause +=
          ' AND (inspecetionName LIKE ? OR inspecetionPerson LIKE ? OR inspecetionMark LIKE ?)';
      whereArgs.add('%$searchKeyword%');
      whereArgs.add('%$searchKeyword%');
      whereArgs.add('%$searchKeyword%');
    }

    // 查询主记录（分页）
    final recordMaps = await db.query(
      'DataInspectionRecord',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'inspectionTime DESC',
      limit: pageSize,
      offset: page * pageSize,
    );

    List<DataInspectionRecordEntity> records = [];

    for (var recordMap in recordMaps) {
      // 创建主记录对象
      DataInspectionRecordEntity record = DataInspectionRecordEntity(
        uid: recordMap['uid'] as String?,
        createTime: recordMap['createTime'] != null
            ? DateTime.parse(recordMap['createTime'] as String)
            : null,
        updateTime: recordMap['updateTime'] != null
            ? DateTime.parse(recordMap['updateTime'] as String)
            : null,
        deleteFlag: recordMap['deleteFlag'] as int?,
        dataInsepectionClassificationUid:
            recordMap['dataInsepectionClassificationUid'] as String?,
        photo: recordMap['photo'] as Uint8List?,
        inspectionTime: recordMap['inspectionTime'] != null
            ? DateTime.parse(recordMap['inspectionTime'] as String)
            : null,
        location: recordMap['location'] as String?,
        inspecetionPerson: recordMap['inspecetionPerson'] as String?,
        inspecetionName: recordMap['inspecetionName'] as String?,
        inspecetionMark: recordMap['inspecetionMark'] as String?,
        inspectionStatue: recordMap['inspectionStatue'] as int?,
      );

      // 查询该记录的所有测试点
      final pointMaps = await db.query(
        'DataInspectionPoint',
        where: 'dataInspectionRecordUid = ? AND deleteFlag = 0',
        whereArgs: [record.uid],
        orderBy: 'createTime ASC',
      );

      List<DataInspectionPointEntity> points = [];

      for (var pointMap in pointMaps) {
        // 创建测试点对象
        DataInspectionPointEntity point = DataInspectionPointEntity(
          uid: pointMap['uid'] as String?,
          createTime: pointMap['createTime'] != null
              ? DateTime.parse(pointMap['createTime'] as String)
              : null,
          updateTime: pointMap['updateTime'] != null
              ? DateTime.parse(pointMap['updateTime'] as String)
              : null,
          deleteFlag: pointMap['deleteFlag'] as int?,
          dataInspectionRecordUId:
              pointMap['dataInspectionRecordUid'] as String?,
          pointName: pointMap['pointName'] as String?,
          pointMark: pointMap['pointMark'] as String?,
        );

        // 查询该测试点的所有数据包
        final packetMaps = await db.query(
          'DataInspectionPacket',
          where: 'dataInspectionPointUid = ? AND deleteFlag = 0',
          whereArgs: [point.uid],
          orderBy: 'createTime ASC',
        );

        List<DataInspectionPacketEntity> packets = [];

        for (var packetMap in packetMaps) {
          DataInspectionPacketEntity packet = DataInspectionPacketEntity(
            uid: packetMap['uid'] as String?,
            createTime: packetMap['createTime'] != null
                ? DateTime.parse(packetMap['createTime'] as String)
                : null,
            updateTime: packetMap['updateTime'] != null
                ? DateTime.parse(packetMap['updateTime'] as String)
                : null,
            deleteFlag: packetMap['deleteFlag'] as int?,
            dataInspectionPointUId:
                packetMap['dataInspectionPointUid'] as String?,
            mtName: packetMap['mtName'] as String?,
            uniteName: packetMap['uniteName'] as String?,
            value: packetMap['value'] as double?,
          );

          packets.add(packet);
        }

        point.packets = packets;
        points.add(point);
      }

      record.points = points;
      records.add(record);
    }

    return records;
  }

  /// 获取最近一次状态为0的巡检记录（未完成的）
  Future<Map<String, dynamic>?> getLastUnfinishedInspection() async {
    try {
      final maps = await query(
        'DataInspectionRecord',
        where:
            'inspectionStatue = 0 AND (deleteFlag IS NULL OR deleteFlag = 0)',
        orderBy: 'createTime DESC',
        limit: 1,
      );

      if (maps.isNotEmpty) {
        return maps.first;
      }
      return null;
    } catch (e) {
      debugPrint("获取未完成巡检记录失败: $e");
      return null;
    }
  }

  /// 获取巡检的测试点列表
  Future<List<Map<String, dynamic>>?> getTestPointsForInspection(
    String inspectionId,
  ) async {
    try {
      final maps = await query(
        'DataInspectionPoint',
        where:
            'dataInspectionRecordUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [inspectionId],
        orderBy: 'pointOrder ASC',
      );

      return maps;
    } catch (e) {
      debugPrint("获取测试点失败: $e");
      return null;
    }
  }

  /// 获取测试点的测试数据
  Future<List<Map<String, dynamic>>?> getTestDataForPoint(
    String testPointId,
  ) async {
    try {
      final maps = await query(
        'DataInspectionPacket',
        where:
            'dataInspectionPointUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [testPointId],
        orderBy: 'createTime ASC',
      );

      return maps;
    } catch (e) {
      debugPrint("获取测试数据失败: $e");
      return null;
    }
  }

  /// 更新巡检信息（基础方法）
  Future<int> updateInspection(
    String inspectionId,
    Map<String, dynamic> data,
  ) async {
    try {
      data['updateTime'] = DateTime.now().toIso8601String();
      return await update(
        'DataInspectionRecord',
        data,
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    } catch (e) {
      debugPrint("更新巡检信息失败: $e");
      throw Exception("更新巡检信息失败: $e");
    }
  }

  // ==================== 数据库维护 ====================

  /// 关闭数据库
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}
