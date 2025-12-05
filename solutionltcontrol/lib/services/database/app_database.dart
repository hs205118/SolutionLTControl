import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';
import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';
import 'package:solutionltcontrol/data/entity/sync_version_entity.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../../data/entity/data_collection_packet_entity.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_inspection_packet_entity.dart';
import '../../data/entity/data_inspection_point_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';

//1. 我们查询采集或者巡检的record记录的时候，会传入userName参数，用来做不同用户的数据管理
//(1) 如果userName为空，则查询记录中userName为空的所有记录
//(2) 如果userName不为空，则查询记录中userName等于传入值的所有记录，并且加上userName is null的记录

//2. 我们的数据要与服务器做同步，上传和下载（用户无感）
//(1) 上传： 当用户创建采集或者巡检记录（用户点击了完成巡检的才上传）的时候，我们会将数据上传到服务器
//(2) 下载： 当用户登录的时候，我们会从服务器下载最新的数据到本地数据库
//(3) 数据冲突处理： 服务器数据优先，下载的数据覆盖本地数据
//(4) 要考虑我们的软件有时候没有网络所以导致没有做数据同步，所以我们要在用户登录成功后，做数据同步操作
//(5) 要考虑我们的数据在本地删除或者服务器做了删除操作，都要处理相关的可能性

//3. 我们的采集数据是可能用户没有登陆的，即userName为空的时候
//(1) 当我们用户登陆的时候，会执行一个操作，将当前userName为空的记录，全部改为当前登陆用户的userName

//4. 希望优化当前类
//(1) 封装有些相同的查询条件，避免重复代码。譬如createDateTime范围查询，userName查询等

/// 数据库操作类 - 优化版本
///
/// 优化要点：
/// 1. 修复 userName 查询逻辑
/// 2. 封装通用查询条件构建器
/// 3. 添加数据同步相关方法
/// 4. 添加用户登录时的数据归属转移
/// 5. 优化代码复用性
class AppDatabase {
  final String _dbName = 'SolutionLTControlDB3.db';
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
    String path = join(documentsDirectory.path, _dbName);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createTables,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _createTables(Database db, int version) async {
    // 创建数据采集记录表
    await db.execute('''
      CREATE TABLE DataCollectionRecord(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        showName TEXT,
        mtCode INTEGER,
        mtName TEXT,
        uniteCode INTEGER,
        uniteName TEXT,
        userName TEXT,
        dataStatus INTEGER DEFAULT 0,
        syncStatus INTEGER DEFAULT 0
      )
    ''');

    // 创建数据采集数据包表
    await db.execute('''
      CREATE TABLE DataCollectionPacket(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        decimalPlaces INTEGER,
        value REAL,
        dataCollectionRecordUId TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE RawDataCollectionRecord(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        showName TEXT,
        userName TEXT,
        dataStatus INTEGER DEFAULT 0,
        syncStatus INTEGER DEFAULT 0
      )
    ''');

    // 创建数据采集数据包表
    await db.execute('''
      CREATE TABLE RawDataCollectionPacket(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        rawData BLOB,
        rawDataCollectionRecordUId TEXT
      )
    ''');

    // 创建数据检查记录表
    await db.execute('''
      CREATE TABLE DataInspectionRecord(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        userName TEXT,
        photo BLOB,
        inspectionTime TEXT,
        location TEXT,
        inspecetionPerson TEXT,
        inspecetionName TEXT,
        inspecetionMark TEXT,
        dataStatus INTEGER DEFAULT 0,
        syncStatus INTEGER DEFAULT 0
      )
    ''');

    // 创建数据检查点表
    await db.execute('''
      CREATE TABLE DataInspectionPoint(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        dataInspectionRecordUId TEXT,
        pointName TEXT,
        pointMark TEXT,
        pointOrder INTEGER DEFAULT 0,
        showName TEXT,
        mtCode INTEGER,
        mtName TEXT,
        uniteCode INTEGER,
        uniteName TEXT
      )
    ''');

    // 创建数据检查数据包表
    await db.execute('''
      CREATE TABLE DataInspectionPacket(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        decimalPlaces INTEGER,
        value REAL,
        dataInspectionPointUId TEXT
      )
    ''');

    // 创建同步日志表
    await db.execute('''
    CREATE TABLE SyncLog(
      uid TEXT PRIMARY KEY,
      createDateTime TEXT,
      updateDateTime TEXT,
      isDeleted INTEGER DEFAULT 0,
      syncTime TEXT,
      syncType TEXT,
      tableName TEXT,
      recordCount INTEGER,
      status TEXT,
      errorMessage TEXT,
      userName TEXT,
      deviceId TEXT,
      durationMs INTEGER,
      details TEXT
    )
  ''');

    //记录版本信息
    await db.execute('''
      CREATE TABLE SyncVersion(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        tableName TEXT,
        lastSyncTime TEXT,
        userName TEXT,
        syncType TEXT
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
      ON DataCollectionRecord(createDateTime DESC)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_record_user 
      ON DataCollectionRecord(userName)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_record_sync 
      ON DataCollectionRecord(syncStatus)
    ''');

    // 数据采集包索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_packet_record 
      ON DataCollectionPacket(dataCollectionRecordUId)
    ''');

    // 巡检记录索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_time 
      ON DataInspectionRecord(inspectionTime DESC)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_user 
      ON DataInspectionRecord(userName)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_statue 
      ON DataInspectionRecord(dataStatus)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_sync 
      ON DataInspectionRecord(syncStatus)
    ''');

    // 巡检点索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_point_record 
      ON DataInspectionPoint(dataInspectionRecordUId)
    ''');

    // 巡检包索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_packet_point 
      ON DataInspectionPacket(dataInspectionPointUId)
    ''');

    // 组合索引
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_composite 
      ON DataInspectionRecord(isDeleted, dataStatus, inspectionTime DESC)
    ''');

    // 创建索引
    await db.execute('''
    CREATE INDEX IF NOT EXISTS idx_sync_log_time 
    ON SyncLog(syncTime DESC)
  ''');

    await db.execute('''
    CREATE INDEX IF NOT EXISTS idx_sync_log_type 
    ON SyncLog(syncType, tableName)
  ''');
  }

  /// 数据库升级处理
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {}

  // ==================== 通用查询条件构建器 ====================

  /// 构建 userName 查询条件
  /// 规则：
  /// - 如果 userName 为空，查询 userName IS NULL 的记录
  /// - 如果 userName 不为空，查询 userName = ? OR userName IS NULL 的记录
  QueryCondition _buildUserNameCondition(String? userName,
      {bool bSync = false}) {
    if (bSync) {
      //如果是同步
      if (userName == null || userName.isEmpty) {
        return QueryCondition(
          where: '(userName IS ?)',
          //给个空值
          args: ['nnxnxnxn'],
        );
      } else {
        return QueryCondition(
          where: '(userName = ?)',
          args: [userName],
        );
      }
    } else {
      if (userName == null || userName.isEmpty) {
        return QueryCondition(
          where: 'userName IS NULL',
          args: [],
        );
      } else {
        return QueryCondition(
          where: '(userName = ? OR userName IS NULL  OR userName IS \'\')',
          args: [userName],
        );
      }
    }
  }

  /// 构建时间范围查询条件
  QueryCondition _buildTimeRangeCondition({
    required String timeColumn,
    DateTime? startTime,
    DateTime? endTime,
  }) {
    List<String> conditions = [];
    List<dynamic> args = [];

    if (startTime != null) {
      conditions.add('$timeColumn >= ?');
      args.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      conditions.add('$timeColumn <= ?');
      args.add(endTime.toIso8601String());
    }

    return QueryCondition(
      where: conditions.isNotEmpty ? conditions.join(' AND ') : null,
      args: args,
    );
  }

  /// 构建删除标记查询条件
  QueryCondition _buildisDeletedCondition() {
    return QueryCondition(
      where: '(isDeleted IS NULL OR isDeleted = 0)',
      args: [],
    );
  }

  /// 构建关键词搜索条件（用于巡检记录）
  QueryCondition _buildSearchCondition(String? searchKeyword) {
    if (searchKeyword == null || searchKeyword.trim().isEmpty) {
      return QueryCondition(where: null, args: []);
    }

    final keyword = '%${searchKeyword.trim()}%';
    return QueryCondition(
      where:
          '(inspecetionName LIKE ? OR inspecetionPerson LIKE ? OR inspecetionMark LIKE ?)',
      args: [keyword, keyword, keyword],
    );
  }

  /// 合并多个查询条件
  QueryCondition _combineConditions(List<QueryCondition> conditions) {
    final validConditions = conditions
        .where((c) => c.where != null && c.where!.isNotEmpty)
        .toList();

    if (validConditions.isEmpty) {
      return QueryCondition(where: null, args: []);
    }

    return QueryCondition(
      where: validConditions.map((c) => '(${c.where})').join(' AND '),
      args: validConditions.expand((c) => c.args).toList(),
    );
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

  // ==================== 用户登录时的数据处理 ====================

  /// 用户登录时，将未登录用户（userName为空）的数据转移到当前用户
  Future<int> transferAnonymousDataToUser(String userName) async {
    if (userName.isEmpty) {
      //throw ArgumentError('userName 不能为空');
      return 0;
    }

    final db = await database;
    int totalTransferred = 0;

    await db.transaction((txn) async {
      // 转移数据采集记录
      final collectionCount = await txn.update(
        'DataCollectionRecord',
        {
          'userName': userName,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where: 'userName IS NULL AND (isDeleted IS NULL OR isDeleted = 0)',
      );
      totalTransferred += collectionCount;

// 新增：转移原始数据采集记录
      final rawCollectionCount = await txn.update(
        'RawDataCollectionRecord',
        {
          'userName': userName,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where: 'userName IS NULL AND (isDeleted IS NULL OR isDeleted = 0)',
      );
      totalTransferred += rawCollectionCount;

      // 转移巡检记录
      final inspectionCount = await txn.update(
        'DataInspectionRecord',
        {
          'userName': userName,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where: 'userName IS NULL AND (isDeleted IS NULL OR isDeleted = 0)',
      );
      totalTransferred += inspectionCount;
    });

    debugPrint('已将 $totalTransferred 条匿名记录转移到用户: $userName');
    return totalTransferred;
  }

  // ==================== 数据同步相关方法 ====================

  /// 获取需要上传的数据采集记录（syncStatus = 0 且已完成的）
  /// 获取需要上传的数据采集记录（包含 packets，一次查询完成）
  Future<List<DataCollectionRecordEntity>> getUnsyncedCollectionRecords(
    String? userName,
  ) async {
    final db = await database;

    // 1. 构建查询条件
    final userCondition = _buildUserNameCondition(userName, bSync: true);
    final deleteCondition = _buildisDeletedCondition();
    final combined = _combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    // 2. 查询所有未同步的记录
    final recordMaps = await db.query(
      'DataCollectionRecord',
      where: combined.where,
      whereArgs: combined.args,
      orderBy: 'createDateTime DESC',
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 3. 提取所有 record UIDs
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();

    // 4. 一次性查询所有 packets（使用 IN 子句）
    final placeholders = List.filled(recordUids.length, '?').join(',');
    final packetMaps = await db.query(
      'DataCollectionPacket',
      where:
          'dataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'createDateTime ASC',
    );

    // 5. 将 packets 按 recordUId 分组
    final Map<String, List<DataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['dataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!.add(DataCollectionPacketEntity.fromMap(packetMap));
    }

    // 6. 组装 records 和 packets
    final records = <DataCollectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = DataCollectionRecordEntity.fromMap(recordMap);
      final recordUid = record.uid;
      record.packets = packetsMap[recordUid] ?? [];
      records.add(record);
    }

    debugPrint(
        '[优化查询] 数据采集记录: ${records.length} 条, packets: ${packetMaps.length} 条');
    return records;
  }

  /// 获取需要上传的原始数据采集记录（包含 packets，一次查询完成）
  Future<List<RawDataCollectionRecordEntity>> getUnsyncedRawCollectionRecords(
    String? userName,
  ) async {
    final db = await database;

    final userCondition = _buildUserNameCondition(userName);
    final deleteCondition = _buildisDeletedCondition();
    final combined = _combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    // 查询所有未同步的记录
    final recordMaps = await db.query(
      'RawDataCollectionRecord',
      where: combined.where,
      whereArgs: combined.args,
      orderBy: 'createDateTime DESC',
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 提取所有 record UIDs
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();

    // 一次性查询所有 packets
    final placeholders = List.filled(recordUids.length, '?').join(',');
    final packetMaps = await db.query(
      'RawDataCollectionPacket',
      where:
          'rawDataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'createDateTime ASC',
    );

    // 将 packets 按 recordUId 分组
    final Map<String, List<RawDataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['rawDataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!
          .add(RawDataCollectionPacketEntity.fromMap(packetMap));
    }

    // 组装 records 和 packets
    final records = <RawDataCollectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = RawDataCollectionRecordEntity.fromMap(recordMap);
      record.packets = packetsMap[record.uid] ?? [];
      records.add(record);
    }

    debugPrint(
        '[优化查询] 原始数据采集记录: ${records.length} 条, packets: ${packetMaps.length} 条');
    return records;
  }

  /// 获取需要上传的巡检记录（包含 points 和 packets，三级关联，两次查询完成）
  Future<List<DataInspectionRecordEntity>> getUnsyncedInspectionRecords(
    String? userName,
  ) async {
    final db = await database;

    final userCondition = _buildUserNameCondition(userName, bSync: true);
    final deleteCondition = _buildisDeletedCondition();
    final combined = _combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    // 1. 查询所有未同步的记录
    final recordMaps = await db.query(
      'DataInspectionRecord',
      where: combined.where,
      whereArgs: combined.args,
      orderBy: 'inspectionTime DESC',
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 2. 提取所有 record UIDs
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();

    // 3. 一次性查询所有 points
    final recordPlaceholders = List.filled(recordUids.length, '?').join(',');
    final pointMaps = await db.query(
      'DataInspectionPoint',
      where:
          'dataInspectionRecordUId IN ($recordPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'pointOrder ASC',
    );

    if (pointMaps.isEmpty) {
      // 如果没有 points，直接返回空 points 的 records
      return recordMaps
          .map((m) => DataInspectionRecordEntity.fromMap(m)..points = [])
          .toList();
    }

    // 4. 提取所有 point UIDs
    final pointUids = pointMaps.map((m) => m['uid'] as String).toList();

    // 5. 一次性查询所有 packets
    final pointPlaceholders = List.filled(pointUids.length, '?').join(',');
    final packetMaps = await db.query(
      'DataInspectionPacket',
      where:
          'dataInspectionPointUId IN ($pointPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: pointUids,
      orderBy: 'createDateTime ASC',
    );

    // 6. 将 packets 按 pointUId 分组
    final Map<String, List<DataInspectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final pointUid = packetMap['dataInspectionPointUId'] as String;
      packetsMap.putIfAbsent(pointUid, () => []);
      packetsMap[pointUid]!.add(DataInspectionPacketEntity.fromMap(packetMap));
    }

    // 7. 将 points 按 recordUId 分组，并附加 packets
    final Map<String, List<DataInspectionPointEntity>> pointsMap = {};
    for (var pointMap in pointMaps) {
      final recordUid = pointMap['dataInspectionRecordUId'] as String;
      final point = DataInspectionPointEntity.fromMap(pointMap);
      point.packets = packetsMap[point.uid] ?? [];

      pointsMap.putIfAbsent(recordUid, () => []);
      pointsMap[recordUid]!.add(point);
    }

    // 8. 组装 records、points 和 packets
    final records = <DataInspectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = DataInspectionRecordEntity.fromMap(recordMap);
      record.points = pointsMap[record.uid] ?? [];
      records.add(record);
    }

    debugPrint(
        '[优化查询] 巡检记录: ${records.length} 条, points: ${pointMaps.length} 条, packets: ${packetMaps.length} 条');
    return records;
  }

  // ==================== 优化的查询方法（支持懒加载和预加载两种模式）====================

  /// 查询数据采集记录（支持预加载 packets）
  Future<List<DataCollectionRecordEntity>> queryDataCollectionRecordsBasic({
    String? strUserName,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
    bool loadPackets = false, // 新增：是否预加载 packets
  }) async {
    final userCondition = _buildUserNameCondition(strUserName);
    final timeCondition = _buildTimeRangeCondition(
      timeColumn: 'createDateTime',
      startTime: startTime,
      endTime: endTime,
    );
    final deleteCondition = _buildisDeletedCondition();
    final searchCondition = _buildSearchConditionCollect(searchKeyword);

    final combined = _combineConditions([
      userCondition,
      timeCondition,
      searchCondition,
      deleteCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    final records = await getDataCollectionRecordsPaged(
      where: combined.where,
      whereArgs: combined.args,
      page: page,
      pageSize: pageSize,
    );

    // 如果需要预加载 packets
    if (loadPackets && records.isNotEmpty) {
      await _batchLoadCollectionPackets(records);
    }

    return records;
  }

  /// 批量加载数据采集记录的 packets
  Future<void> _batchLoadCollectionPackets(
    List<DataCollectionRecordEntity> records,
  ) async {
    if (records.isEmpty) return;

    final db = await database;
    final recordUids = records.map((r) => r.uid).toList();
    final placeholders = List.filled(recordUids.length, '?').join(',');

    final packetMaps = await db.query(
      'DataCollectionPacket',
      where:
          'dataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
    );

    // 按 recordUId 分组
    final Map<String, List<DataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['dataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!.add(DataCollectionPacketEntity.fromMap(packetMap));
    }

    // 附加到 records
    for (var record in records) {
      record.packets = packetsMap[record.uid] ?? [];
    }
  }

  /// 查询巡检记录（支持预加载 points 和 packets）
  Future<List<DataInspectionRecordEntity>> queryDataInspectionRecordsBasic({
    String? userName,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
    bool loadPoints = false, // 新增：是否预加载 points 和 packets
  }) async {
    final userCondition = _buildUserNameCondition(userName);
    final timeCondition = _buildTimeRangeCondition(
      timeColumn: 'inspectionTime',
      startTime: startTime,
      endTime: endTime,
    );
    final searchCondition = _buildSearchCondition(searchKeyword);
    final deleteCondition = _buildisDeletedCondition();

    final combined = _combineConditions([
      userCondition,
      timeCondition,
      searchCondition,
      deleteCondition,
    ]);

    final records = await getDataInspectionRecordsPaged(
      where: combined.where,
      whereArgs: combined.args,
      page: page,
      pageSize: pageSize,
    );

    // 如果需要预加载 points 和 packets
    if (loadPoints && records.isNotEmpty) {
      await _batchLoadInspectionPointsAndPackets(records);
    }

    return records;
  }

  /// 批量加载巡检记录的 points 和 packets（两次查询完成）
  Future<void> _batchLoadInspectionPointsAndPackets(
    List<DataInspectionRecordEntity> records,
  ) async {
    if (records.isEmpty) return;

    final db = await database;

    // 1. 获取所有 record UIDs
    final recordUids = records.map((r) => r.uid).toList();
    final recordPlaceholders = List.filled(recordUids.length, '?').join(',');

    // 2. 一次性查询所有 points
    final pointMaps = await db.query(
      'DataInspectionPoint',
      where:
          'dataInspectionRecordUId IN ($recordPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'pointOrder ASC',
    );

    if (pointMaps.isEmpty) {
      // 如果没有 points，设置空列表
      for (var record in records) {
        record.points = [];
      }
      return;
    }

    // 3. 获取所有 point UIDs
    final pointUids = pointMaps.map((m) => m['uid'] as String).toList();
    final pointPlaceholders = List.filled(pointUids.length, '?').join(',');

    // 4. 一次性查询所有 packets
    final packetMaps = await db.query(
      'DataInspectionPacket',
      where:
          'dataInspectionPointUId IN ($pointPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: pointUids,
      orderBy: 'createDateTime ASC',
    );

    // 5. 按 pointUId 分组 packets
    final Map<String, List<DataInspectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final pointUid = packetMap['dataInspectionPointUId'] as String;
      packetsMap.putIfAbsent(pointUid, () => []);
      packetsMap[pointUid]!.add(DataInspectionPacketEntity.fromMap(packetMap));
    }

    // 6. 按 recordUId 分组 points，并附加 packets
    final Map<String, List<DataInspectionPointEntity>> pointsMap = {};
    for (var pointMap in pointMaps) {
      final recordUid = pointMap['dataInspectionRecordUId'] as String;
      final point = DataInspectionPointEntity.fromMap(pointMap);
      point.packets = packetsMap[point.uid] ?? [];

      pointsMap.putIfAbsent(recordUid, () => []);
      pointsMap[recordUid]!.add(point);
    }

    // 7. 附加到 records
    for (var record in records) {
      record.points = pointsMap[record.uid] ?? [];
    }
  }

  /// 优化的查询巡检记录方法（完整数据，使用预加载）
  Future<List<DataInspectionRecordEntity>> queryDataInspectionRecords({
    String? userName,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
  }) async {
    return await queryDataInspectionRecordsBasic(
      userName: userName,
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
      page: page,
      pageSize: pageSize,
      loadPoints: true, // 自动预加载
    );
  }

  /// 优化：批量查询指定 UIDs 的记录（用于同步场景）
  Future<List<DataCollectionRecordEntity>> getCollectionRecordsByUids(
      List<String> uids,
      {bool loadPackets = true}) async {
    if (uids.isEmpty) return [];

    final db = await database;
    final placeholders = List.filled(uids.length, '?').join(',');

    final recordMaps = await db.query(
      'DataCollectionRecord',
      where: 'uid IN ($placeholders)',
      whereArgs: uids,
    );

    final records =
        recordMaps.map((m) => DataCollectionRecordEntity.fromMap(m)).toList();

    if (loadPackets && records.isNotEmpty) {
      await _batchLoadCollectionPackets(records);
    }

    return records;
  }

  /// 优化：批量查询指定 UIDs 的巡检记录
  Future<List<DataInspectionRecordEntity>> getInspectionRecordsByUids(
      List<String> uids,
      {bool loadPoints = true}) async {
    if (uids.isEmpty) return [];

    final db = await database;
    final placeholders = List.filled(uids.length, '?').join(',');

    final recordMaps = await db.query(
      'DataInspectionRecord',
      where: 'uid IN ($placeholders)',
      whereArgs: uids,
    );

    final records =
        recordMaps.map((m) => DataInspectionRecordEntity.fromMap(m)).toList();

    if (loadPoints && records.isNotEmpty) {
      await _batchLoadInspectionPointsAndPackets(records);
    }

    return records;
  }

  /// 新增：获取所有需要同步的、被标记为删除的记录UID
  Future<List<String>> getUnsyncedDeletedRecordUids(String? userName) async {
    final db = await database;
    final List<String> uids = [];
    final tables = [
      'DataCollectionRecord',
      'DataInspectionRecord',
      'RawDataCollectionRecord'
    ];

    for (var table in tables) {
      final userCondition = _buildUserNameCondition(userName);
      final combined = _combineConditions([
        userCondition,
        QueryCondition(where: 'isDeleted = 1 AND syncStatus = 0', args: []),
      ]);
      final results = await db.query(table,
          columns: ['uid'], where: combined.where, whereArgs: combined.args);
      uids.addAll(results.map((map) => map['uid'] as String));
    }
    return uids;
  }

  /// 新增：批量将记录标记为已同步（通常用于删除操作后）
  Future<void> markRecordsAsSynced(List<String> uids) async {
    if (uids.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    final now = DateTime.now().toIso8601String();
    final tables = [
      'DataCollectionRecord',
      'DataInspectionRecord',
      'RawDataCollectionRecord'
    ];

    for (var table in tables) {
      for (var uid in uids) {
        batch.update(table, {'syncStatus': 1, 'updateDateTime': now},
            where: 'uid = ?', whereArgs: [uid]);
      }
    }
    await batch.commit(noResult: true);
  }

  /// 标记数据采集记录为已同步
  Future<int> markCollectionRecordAsSynced(
    String uid,
    String? serverupdateDateTime,
  ) async {
    await update(
      'DataCollectionRecord',
      {
        'syncStatus': 1,
        'updateDateTime': DateTime.now().toIso8601String(),
      },
      where: 'uid = ?',
      whereArgs: [uid],
    );
    return 0;
  }

  /// 新增：标记原始数据采集记录为已同步
  Future<int> markRawCollectionRecordAsSynced(
    String uid,
    String? serverupdateDateTime,
  ) async {
    await update(
      'RawDataCollectionRecord',
      {
        'syncStatus': 1,
        'updateDateTime': DateTime.now().toIso8601String(),
      },
      where: 'uid = ?',
      whereArgs: [uid],
    );
    return 0;
  }

  /// 标记巡检记录为已同步
  Future<int> markInspectionRecordAsSynced(
    String uid,
    String? serverupdateDateTime,
  ) async {
    await update(
      'DataInspectionRecord',
      {
        'syncStatus': 1,
        'updateDateTime': DateTime.now().toIso8601String(),
      },
      where: 'uid = ?',
      whereArgs: [uid],
    );
    return 0;
  }

  /// 修改：从服务器同步一批数据到本地（覆盖策略）
  Future<void> syncCollectionRecordsFromServer(
      List<DataCollectionRecordEntity> records) async {
    if (records.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (var record in records) {
        await _syncSingleCollectionRecordWithTxn(
            txn, record, record.packets ?? []);
      }
    });
  }

  Future<void> _syncSingleCollectionRecordWithTxn(
      Transaction txn,
      DataCollectionRecordEntity record,
      List<DataCollectionPacketEntity> packets) async {
    final existing = await txn.query('DataCollectionRecord',
        where: 'uid = ?', whereArgs: [record.uid]);
    final recordMap = record.toMap(true)..['syncStatus'] = 1;

    if (existing.isNotEmpty) {
      await txn.update('DataCollectionRecord', recordMap,
          where: 'uid = ?', whereArgs: [record.uid]);
      await txn.delete('DataCollectionPacket',
          where: 'dataCollectionRecordUId = ?', whereArgs: [record.uid]);
    } else {
      await txn.insert('DataCollectionRecord', recordMap);
    }
    for (var packet in packets) {
      await txn.insert('DataCollectionPacket', packet.toMap(true));
    }
  }

  /// 修改：从服务器同步一批原始数据采集记录到本地
  Future<void> syncRawCollectionRecordsFromServer(
      List<RawDataCollectionRecordEntity> records) async {
    if (records.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (var record in records) {
        final existing = await txn.query('RawDataCollectionRecord',
            where: 'uid = ?', whereArgs: [record.uid]);
        final recordMap = record.toMap(true)..['syncStatus'] = 1;
        if (existing.isNotEmpty) {
          await txn.update('RawDataCollectionRecord', recordMap,
              where: 'uid = ?', whereArgs: [record.uid]);
          await txn.delete('RawDataCollectionPacket',
              where: 'rawDataCollectionRecordUId = ?', whereArgs: [record.uid]);
        } else {
          await txn.insert('RawDataCollectionRecord', recordMap);
        }
        if (record.packets != null) {
          for (var packet in record.packets!) {
            await txn.insert('RawDataCollectionPacket', packet.toMap(true));
          }
        }
      }
    });
  }

  /// 修改：从服务器同步一批巡检数据到本地
  Future<void> syncInspectionRecordsFromServer(
      List<DataInspectionRecordEntity> records) async {
    if (records.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (var record in records) {
        await _syncSingleInspectionRecordWithTxn(
            txn, record, record.points ?? []);
      }
    });
  }

  Future<void> _syncSingleInspectionRecordWithTxn(
      Transaction txn,
      DataInspectionRecordEntity record,
      List<DataInspectionPointEntity> points) async {
    final existing = await txn.query('DataInspectionRecord',
        where: 'uid = ?', whereArgs: [record.uid]);
    final recordMap = record.toMap(true)..['syncStatus'] = 1;

    if (existing.isNotEmpty) {
      await txn.update('DataInspectionRecord', recordMap,
          where: 'uid = ?', whereArgs: [record.uid]);
      final oldPoints = await txn.query('DataInspectionPoint',
          columns: ['uid'],
          where: 'dataInspectionRecordUId = ?',
          whereArgs: [record.uid]);
      for (var point in oldPoints) {
        await txn.delete('DataInspectionPacket',
            where: 'dataInspectionPointUId = ?', whereArgs: [point['uid']]);
      }
      await txn.delete('DataInspectionPoint',
          where: 'dataInspectionRecordUId = ?', whereArgs: [record.uid]);
    } else {
      await txn.insert('DataInspectionRecord', recordMap);
    }

    for (var point in points) {
      await txn.insert('DataInspectionPoint', point.toMap(true));
      if (point.packets != null) {
        for (var packet in point.packets!) {
          await txn.insert('DataInspectionPacket', packet.toMap(true));
        }
      }
    }
  }

  /// 修改：统一处理所有类型的删除记录
  Future<void> syncDeletedRecords(List<String> deletedUids) async {
    if (deletedUids.isEmpty) return;
    await syncDeletedCollectionRecords(deletedUids);
    await syncDeletedInspectionRecords(deletedUids);
    await syncDeletedRawCollectionRecords(deletedUids);
  }

  /// 从服务器同步数据到本地（覆盖策略）
  Future<void> syncCollectionRecordFromServer(
    DataCollectionRecordEntity record,
    List<DataCollectionPacketEntity> packets,
  ) async {
    final db = await database;

    await db.transaction((txn) async {
      // 检查本地是否存在
      final existing = await txn.query(
        'DataCollectionRecord',
        where: 'uid = ?',
        whereArgs: [record.uid],
      );

      if (existing.isNotEmpty) {
        // 更新记录
        await txn.update(
          'DataCollectionRecord',
          {
            ...record.toMap(true),
            'syncStatus': 1,
            'updateDateTime': DateTime.now().toIso8601String(),
          },
          where: 'uid = ?',
          whereArgs: [record.uid],
        );

        // 删除旧的 packets
        await txn.delete(
          'DataCollectionPacket',
          where: 'dataCollectionRecordUId = ?',
          whereArgs: [record.uid],
        );
      } else {
        // 插入新记录
        await txn.insert('DataCollectionRecord', {
          ...record.toMap(true),
          'syncStatus': 1,
          'updateDateTime': DateTime.now().toIso8601String(),
        });
      }

      // 插入新的 packets
      for (var packet in packets) {
        await txn.insert('DataCollectionPacket', packet.toMap(true));
      }
    });
  }

  /// 新增：从服务器同步原始数据采集记录到本地
  Future<void> syncRawCollectionRecordFromServer(
    RawDataCollectionRecordEntity record,
    List<RawDataCollectionPacketEntity> packets,
  ) async {
    final db = await database;

    await db.transaction((txn) async {
      final existing = await txn.query(
        'RawDataCollectionRecord',
        where: 'uid = ?',
        whereArgs: [record.uid],
      );

      if (existing.isNotEmpty) {
        await txn.update(
          'RawDataCollectionRecord',
          {...record.toMap(true), 'syncStatus': 1},
          where: 'uid = ?',
          whereArgs: [record.uid],
        );
        await txn.delete(
          'RawDataCollectionPacket',
          where: 'rawDataCollectionRecordUId = ?',
          whereArgs: [record.uid],
        );
      } else {
        await txn.insert('RawDataCollectionRecord',
            {...record.toMap(true), 'syncStatus': 1});
      }

      for (var packet in packets) {
        await txn.insert('RawDataCollectionPacket', packet.toMap(true));
      }
    });
  }

  /// 从服务器同步巡检数据到本地（覆盖策略）
  Future<void> syncInspectionRecordFromServer(
    DataInspectionRecordEntity record,
    List<DataInspectionPointEntity> points,
  ) async {
    final db = await database;

    await db.transaction((txn) async {
      // 检查本地是否存在
      final existing = await txn.query(
        'DataInspectionRecord',
        where: 'uid = ?',
        whereArgs: [record.uid],
      );

      if (existing.isNotEmpty) {
        // 更新记录
        await txn.update(
          'DataInspectionRecord',
          {
            ...record.toMap(true),
            'syncStatus': 1,
            'updateDateTime': DateTime.now().toIso8601String(),
          },
          where: 'uid = ?',
          whereArgs: [record.uid],
        );

        // 删除旧的关联数据
        final oldPoints = await txn.query(
          'DataInspectionPoint',
          columns: ['uid'],
          where: 'dataInspectionRecordUId = ?',
          whereArgs: [record.uid],
        );

        for (var point in oldPoints) {
          await txn.delete(
            'DataInspectionPacket',
            where: 'dataInspectionPointUId = ?',
            whereArgs: [point['uid']],
          );
        }

        await txn.delete(
          'DataInspectionPoint',
          where: 'dataInspectionRecordUId = ?',
          whereArgs: [record.uid],
        );
      } else {
        // 插入新记录
        await txn.insert('DataInspectionRecord', {
          ...record.toMap(true),
          'syncStatus': 1,
          'updateDateTime': DateTime.now().toIso8601String(),
        });
      }

      // 插入新的 points 和 packets
      for (var point in points) {
        await txn.insert('DataInspectionPoint', point.toMap(true));

        if (point.packets != null) {
          for (var packet in point.packets!) {
            await txn.insert('DataInspectionPacket', packet.toMap(true));
          }
        }
      }
    });
  }

  /// 处理服务器端删除的记录（本地也标记删除）
  Future<void> syncDeletedCollectionRecords(List<String> deletedUids) async {
    if (deletedUids.isEmpty) return;

    final db = await database;
    final batch = db.batch();
    final now = DateTime.now().toIso8601String();

    for (var uid in deletedUids) {
      batch.update(
        'DataCollectionRecord',
        {'isDeleted': 1, 'updateDateTime': now},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }

    await batch.commit(noResult: true);
  }

  /// 新增：处理服务器端删除的原始数据记录
  Future<void> syncDeletedRawCollectionRecords(List<String> deletedUids) async {
    if (deletedUids.isEmpty) return;

    final db = await database;
    final batch = db.batch();
    final now = DateTime.now().toIso8601String();

    for (var uid in deletedUids) {
      batch.update(
        'RawDataCollectionRecord',
        {'isDeleted': 1, 'updateDateTime': now},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }
    await batch.commit(noResult: true);
  }

  /// 处理服务器端删除的巡检记录（本地也标记删除）
  Future<void> syncDeletedInspectionRecords(List<String> deletedUids) async {
    if (deletedUids.isEmpty) return;

    final db = await database;
    final batch = db.batch();
    final now = DateTime.now().toIso8601String();

    for (var uid in deletedUids) {
      batch.update(
        'DataInspectionRecord',
        {'isDeleted': 1, 'updateDateTime': now},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }

    await batch.commit(noResult: true);
  }
// ==================== 原始数据采集记录查询 ====================

  /// 新增：查询原始数据采集记录基本信息（支持分页）
  Future<List<RawDataCollectionRecordEntity>>
      queryRawDataCollectionRecordsBasic({
    String? strUserName,
    DateTime? startTime,
    DateTime? endTime,
    int page = 0,
    int pageSize = 20,
  }) async {
    final userCondition = _buildUserNameCondition(strUserName);
    final timeCondition = _buildTimeRangeCondition(
      timeColumn: 'createDateTime',
      startTime: startTime,
      endTime: endTime,
    );
    final deleteCondition = _buildisDeletedCondition();

    final combined = _combineConditions([
      userCondition,
      timeCondition,
      deleteCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    return await getRawDataCollectionRecordsPaged(
      where: combined.where,
      whereArgs: combined.args,
      page: page,
      pageSize: pageSize,
    );
  }

  /// 新增：分页查询原始数据采集记录
  Future<List<RawDataCollectionRecordEntity>> getRawDataCollectionRecordsPaged({
    String? where,
    List<dynamic>? whereArgs,
    int page = 0,
    int pageSize = 20,
  }) async {
    final db = await database;
    final offset = page * pageSize;

    final buffer = StringBuffer();
    buffer.write('SELECT r.*, (');
    buffer.write(' SELECT COUNT(*) FROM RawDataCollectionPacket p ');
    buffer.write(' WHERE p.rawDataCollectionRecordUId = r.uid ');
    buffer.write(' AND (p.isDeleted IS NULL OR p.isDeleted = 0)');
    buffer.write(') AS subDataCount ');
    buffer.write('FROM RawDataCollectionRecord r ');

    List<dynamic> args = [];
    if (where != null && where.isNotEmpty) {
      buffer.write('WHERE $where ');
      args.addAll(whereArgs ?? []);
    }

    buffer.write('ORDER BY r.createDateTime DESC ');
    buffer.write('LIMIT $pageSize OFFSET $offset');

    final maps = await db.rawQuery(buffer.toString(), args);
    return maps.map((e) => RawDataCollectionRecordEntity.fromMap(e)).toList();
  }

  /// 新增：获取原始数据采集记录总数
  Future<int> getRawDataCollectionRecordsCount({
    String? strUserName,
    DateTime? startTime,
    DateTime? endTime,
  }) async {
    final userCondition = _buildUserNameCondition(strUserName);
    final timeCondition = _buildTimeRangeCondition(
      timeColumn: 'createDateTime',
      startTime: startTime,
      endTime: endTime,
    );
    final deleteCondition = _buildisDeletedCondition();

    final combined = _combineConditions([
      userCondition,
      timeCondition,
      deleteCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM RawDataCollectionRecord WHERE ${combined.where}',
      combined.args,
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// 新增：获取原始数据采集包数据
  Future<List<RawDataCollectionPacketEntity>> getRawDataCollectionPacketsById(
    String strId,
  ) async {
    final maps = await query(
      'RawDataCollectionPacket',
      where:
          'rawDataCollectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: [strId],
    );
    return maps
        .map((map) => RawDataCollectionPacketEntity.fromMap(map))
        .toList();
  }

  /// 新增：通用获取原始数据包方法
  Future<List<RawDataCollectionRecordEntity>> getRawDataCollectionRecords({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'RawDataCollectionRecord',
      where: where,
      whereArgs: whereArgs,
    );
    return maps
        .map((map) => RawDataCollectionRecordEntity.fromMap(map))
        .toList();
  }

  // ==================== 数据采集记录查询（优化版） ====================

  QueryCondition _buildSearchConditionCollect(String? searchKeyword) {
    if (searchKeyword == null || searchKeyword.trim().isEmpty) {
      return QueryCondition(where: null, args: []);
    }

    final keyword = '%${searchKeyword.trim()}%';
    return QueryCondition(
      where: '(mtName LIKE ? OR uniteName LIKE ? )',
      args: [keyword, keyword],
    );
  }

  Future<bool> deleteRawDataCollectionData(String strCollectionDataUId) async {
    try {
      final db = await database;
      // 开始事务
      await db.transaction((txn) async {
        // 删除数据采集包
        await txn.delete(
          'RawDataCollectionPacket',
          where: 'rawDataCollectionRecordUId = ?',
          whereArgs: [strCollectionDataUId],
        );

        // 删除数据采集记录
        await txn.delete(
          'RawDataCollectionRecord',
          where: 'uid = ?',
          whereArgs: [strCollectionDataUId],
        );
      });

      return true;
    } catch (e) {
      debugPrint("删除巡检失败: $e");
      return false;
    }
  }

  Future<bool> deleteCollectionData(String strCollectionDataUId) async {
    try {
      final db = await database;
      // 开始事务
      await db.transaction((txn) async {
        // 删除数据采集包
        await txn.delete(
          'DataCollectionPacket',
          where: 'dataCollectionRecordUId = ?',
          whereArgs: [strCollectionDataUId],
        );

        // 删除数据采集记录
        await txn.delete(
          'DataCollectionRecord',
          where: 'uid = ?',
          whereArgs: [strCollectionDataUId],
        );
      });

      return true;
    } catch (e) {
      debugPrint("删除巡检失败: $e");
      return false;
    }
  }

  /// 分页查询数据采集记录
  Future<List<DataCollectionRecordEntity>> getDataCollectionRecordsPaged({
    String? where,
    List<dynamic>? whereArgs,
    int page = 0,
    int pageSize = 20,
  }) async {
    final db = await database;
    final offset = page * pageSize;

    final buffer = StringBuffer();
    buffer.write('SELECT r.*, (');
    buffer.write(' SELECT COUNT(*) FROM DataCollectionPacket p ');
    buffer.write(' WHERE p.dataCollectionRecordUId = r.uid ');
    buffer.write('   AND (p.isDeleted IS NULL OR p.isDeleted = 0)');
    buffer.write(') AS subDataCount ');
    buffer.write('FROM DataCollectionRecord r ');

    List<dynamic> args = [];
    if (where != null && where.isNotEmpty) {
      buffer.write('WHERE $where ');
      args.addAll(whereArgs ?? []);
    }

    buffer.write('ORDER BY r.createDateTime DESC ');
    buffer.write('LIMIT $pageSize OFFSET $offset');

    final maps = await db.rawQuery(buffer.toString(), args);
    return maps.map((e) => DataCollectionRecordEntity.fromMap(e)).toList();
  }

  /// 获取数据采集记录总数
  Future<int> getDataCollectionRecordsCount({
    String? strUserName,
    DateTime? startTime,
    DateTime? endTime,
  }) async {
    final userCondition = _buildUserNameCondition(strUserName);
    final timeCondition = _buildTimeRangeCondition(
      timeColumn: 'createDateTime',
      startTime: startTime,
      endTime: endTime,
    );
    final deleteCondition = _buildisDeletedCondition();

    final combined = _combineConditions([
      userCondition,
      timeCondition,
      deleteCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM DataCollectionRecord WHERE ${combined.where}',
      combined.args,
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// 获取数据采集包数据
  Future<List<DataCollectionPacketEntity>> getDataCollectionPacketsById(
    String strId,
  ) async {
    return await getDataCollectionPackets(
      where:
          'dataCollectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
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

  // ==================== 巡检记录查询（优化版） ====================

  /// 分页查询巡检记录
  Future<List<DataInspectionRecordEntity>> getDataInspectionRecordsPaged({
    String? where,
    List<dynamic>? whereArgs,
    int page = 0,
    int pageSize = 20,
  }) async {
    String finalWhere = 'dataStatus = 1';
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
    String? strUserName,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    final userCondition = _buildUserNameCondition(strUserName);
    final timeCondition = _buildTimeRangeCondition(
      timeColumn: 'inspectionTime',
      startTime: startTime,
      endTime: endTime,
    );
    final searchCondition = _buildSearchCondition(searchKeyword);
    final deleteCondition = _buildisDeletedCondition();

    final combined = _combineConditions([
      userCondition,
      timeCondition,
      searchCondition,
      deleteCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM DataInspectionRecord WHERE ${combined.where}',
      combined.args,
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// 获取巡检测试点数据
  Future<List<DataInspectionPointEntity>> getDataInspectionPointsById(
      String strId) async {
    var vPoints = await getDataInspectionPoints(
      where:
          'dataInspectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: [strId],
    );
    for (var point in vPoints) {
      point.packets = await getDataInspectionPackets(
        where:
            'dataInspectionPointUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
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
// ==================== 原始数据采集数据包相关 ====================

  Future<int> insertRawDataCollectionPacket(
    RawDataCollectionPacketEntity entity,
  ) async {
    return await insert('RawDataCollectionPacket', entity.toMap(true));
  }

  // ==================== 原始数据采集记录相关 ====================

  Future<int> insertRawDataCollectionRecord(
    RawDataCollectionRecordEntity entity,
  ) async {
    return await insert('RawDataCollectionRecord', entity.toMap(true));
  }

  Future<bool> updateRawCollectionRecordStatus(String uid, int status) async {
    return await update(
          'RawDataCollectionRecord',
          {
            'dataStatus': status,
            'updateDateTime': DateTime.now().toIso8601String()
          },
          where: 'uid = ?',
          whereArgs: [uid],
        ) >
        0;
  }

  /// 批量软删除原始数据采集记录
  Future<bool> deleteRawDataCollectionRecords(List<String> uids) async {
    if (uids.isEmpty) return true;
    final db = await database;
    final batch = db.batch();
    for (var uid in uids) {
      batch.update(
        'RawDataCollectionRecord',
        {'isDeleted': 1, 'updateDateTime': DateTime.now().toIso8601String()},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }
    await batch.commit(noResult: true);

    return true;
  }

  // ... (现有数据采集记录相关) ...

  // ==================== 数据归档与清理 ====================

  /// 新增：归档旧的原始数据采集记录
  Future<int> archiveOldRawCollectionRecords({
    int days = 90,
    bool hardDelete = false,
  }) async {
    final db = await database;
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    final cutoffTime = cutoffDate.toIso8601String();

    if (hardDelete) {
      final records = await db.query(
        'RawDataCollectionRecord',
        columns: ['uid'],
        where: 'createDateTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );
      for (var record in records) {
        await db.delete(
          'RawDataCollectionPacket',
          where: 'rawDataCollectionRecordUId = ?',
          whereArgs: [record['uid']],
        );
      }
      return await db.delete(
        'RawDataCollectionRecord',
        where: 'createDateTime < ?',
        whereArgs: [cutoffTime],
      );
    } else {
      return await db.update(
        'RawDataCollectionRecord',
        {'isDeleted': 1, 'updateDateTime': DateTime.now().toIso8601String()},
        where: 'createDateTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );
    }
  }
  // ==================== 数据采集数据包相关 ====================

  Future<int> insertDataCollectionPacket(
    DataCollectionPacketEntity entity,
  ) async {
    return await insert('DataCollectionPacket', entity.toMap(true));
  }

  Future<int> updateDataCollectionPacket(
    DataCollectionPacketEntity entity,
  ) async {
    return await update(
      'DataCollectionPacket',
      entity.toMap(true),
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
    return await insert('DataCollectionRecord', entity.toMap(true));
  }

  Future<bool> updateCollectionRecordStatus(String uid, int status) async {
    debugPrint("更新巡检记录状态: uid=$uid, status=$status");
    return await update(
          'DataCollectionRecord',
          {
            'dataStatus': status,
            'updateDateTime': DateTime.now().toIso8601String(),
          },
          where: 'uid = ?',
          whereArgs: [uid],
        ) >
        0;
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
      entity.toMap(true),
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
        {'isDeleted': 1, 'updateDateTime': DateTime.now().toIso8601String()},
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
        {'isDeleted': 1, 'updateDateTime': DateTime.now().toIso8601String()},
        where: 'uid = ?',
        whereArgs: [uid],
      );
    }

    await batch.commit(noResult: true);
  }

  // ==================== 数据检查数据包相关 ====================

  Future<int> insertDataInspectionPacket(
    DataInspectionPacketEntity entity,
  ) async {
    return await insert('DataInspectionPacket', entity.toMap(true));
  }

  Future<int> updateDataInspectionPacket(
    DataInspectionPacketEntity entity,
  ) async {
    return await update(
      'DataInspectionPacket',
      entity.toMap(true),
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
        {'isDeleted': 1, 'updateDateTime': DateTime.now().toIso8601String()},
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
    return await insert('DataInspectionPoint', entity.toMap(true));
  }

  Future<int> updateDataInspectionPoint(
    DataInspectionPointEntity entity,
  ) async {
    return await update(
      'DataInspectionPoint',
      entity.toMap(true),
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
    return await insert('DataInspectionRecord', entity.toMap(true));
  }

  Future<int> updateDataInspectionRecord(
    DataInspectionRecordEntity entity,
  ) async {
    return await update(
      'DataInspectionRecord',
      entity.toMap(true),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<bool> updateInspectionStatus(String uid, int status) async {
    debugPrint("更新巡检记录状态: uid=$uid, status=$status");
    return await update(
          'DataInspectionRecord',
          {
            'dataStatus': status,
            'updateDateTime': DateTime.now().toIso8601String(),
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
        {'isDeleted': 1, 'updateDateTime': DateTime.now().toIso8601String()},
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
          {'isDeleted': 1, 'updateDateTime': now},
          where: 'dataInspectionPointUId = ?',
          whereArgs: [point['uid']],
        );
      }

      // 3. 软删除所有测试点
      await txn.update(
        'DataInspectionPoint',
        {'isDeleted': 1, 'updateDateTime': now},
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      // 4. 软删除巡检记录
      await txn.update(
        'DataInspectionRecord',
        {'isDeleted': 1, 'updateDateTime': now},
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    });
  }

  // ==================== 巡检相关辅助方法 ====================

  /// 获取最近一次状态为0的巡检记录（未完成的）
  Future<Map<String, dynamic>?> getLastUnfinishedInspection() async {
    try {
      final maps = await query(
        'DataInspectionRecord',
        where: 'dataStatus = 0 AND (isDeleted IS NULL OR isDeleted = 0)',
        orderBy: 'createDateTime DESC',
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
            'dataInspectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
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
            'dataInspectionPointUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [testPointId],
        orderBy: 'createDateTime ASC',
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
      data['updateDateTime'] = DateTime.now().toIso8601String();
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

  // ==================== 数据归档与清理 ====================

  /// 归档旧数据（将超过指定天数的数据标记为已删除）
  Future<int> archiveOldCollectionRecords({
    int days = 90,
    bool hardDelete = false,
  }) async {
    final db = await database;
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    final cutoffTime = cutoffDate.toIso8601String();

    if (hardDelete) {
      final records = await db.query(
        'DataCollectionRecord',
        columns: ['uid'],
        where: 'createDateTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );

      int deletedCount = 0;
      for (var record in records) {
        final uid = record['uid'] as String;

        await db.delete(
          'DataCollectionPacket',
          where: 'dataCollectionRecordUId = ?',
          whereArgs: [uid],
        );

        await db.delete(
          'DataCollectionRecord',
          where: 'uid = ?',
          whereArgs: [uid],
        );

        deletedCount++;
      }
      // 新增：同时归档原始数据
      await archiveOldRawCollectionRecords(days: days, hardDelete: hardDelete);
      return deletedCount;
    } else {
      return await db.update(
        'DataCollectionRecord',
        {'isDeleted': 1, 'updateDateTime': DateTime.now().toIso8601String()},
        where: 'createDateTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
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
        where: 'inspectionTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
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
        {'isDeleted': 1, 'updateDateTime': DateTime.now().toIso8601String()},
        where: 'inspectionTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );
    }
  }

  /// 硬删除巡检记录及其关联数据
  Future<void> _hardDeleteInspectionRecord(String inspectionId) async {
    final db = await database;

    await db.transaction((txn) async {
      final testPoints = await txn.query(
        'DataInspectionPoint',
        columns: ['uid'],
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      for (var point in testPoints) {
        await txn.delete(
          'DataInspectionPacket',
          where: 'dataInspectionPointUId = ?',
          whereArgs: [point['uid']],
        );
      }

      await txn.delete(
        'DataInspectionPoint',
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      await txn.delete(
        'DataInspectionRecord',
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    });
  }

  // 添加同步日志相关方法
  /// 插入同步日志
  Future<int> insertSyncLog(SyncLogEntity entity) async {
    return await insert('SyncLog', entity.toMap(true));
  }

  /// 查询同步日志
  Future<List<SyncLogEntity>> querySyncLogs({
    DateTime? startTime,
    DateTime? endTime,
    String? syncType,
    String? tableName,
    String? userName,
    int page = 0,
    int pageSize = 20,
  }) async {
    List<String> conditions = [];
    List<dynamic> args = [];

    if (startTime != null) {
      conditions.add('syncTime >= ?');
      args.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      conditions.add('syncTime <= ?');
      args.add(endTime.toIso8601String());
    }

    if (syncType != null && syncType.isNotEmpty) {
      conditions.add('syncType = ?');
      args.add(syncType);
    }

    if (tableName != null && tableName.isNotEmpty) {
      conditions.add('tableName = ?');
      args.add(tableName);
    }

    if (userName != null && userName.isNotEmpty) {
      conditions.add('userName = ?');
      args.add(userName);
    }

    final where = conditions.isNotEmpty ? conditions.join(' AND ') : null;
    final offset = page * pageSize;

    final maps = await query(
      'SyncLog',
      where: where,
      whereArgs: args.isNotEmpty ? args : null,
      orderBy: 'syncTime DESC',
      limit: pageSize,
      offset: offset,
    );

    return maps.map((map) => SyncLogEntity.fromMap(map)).toList();
  }

  /// 获取同步日志总数
  Future<int> getSyncLogsCount({
    DateTime? startTime,
    DateTime? endTime,
    String? syncType,
    String? tableName,
    String? userName,
  }) async {
    List<String> conditions = [];
    List<dynamic> args = [];

    if (startTime != null) {
      conditions.add('syncTime >= ?');
      args.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      conditions.add('syncTime <= ?');
      args.add(endTime.toIso8601String());
    }

    if (syncType != null && syncType.isNotEmpty) {
      conditions.add('syncType = ?');
      args.add(syncType);
    }

    if (tableName != null && tableName.isNotEmpty) {
      conditions.add('tableName = ?');
      args.add(tableName);
    }

    if (userName != null && userName.isNotEmpty) {
      conditions.add('userName = ?');
      args.add(userName);
    }

    final where = conditions.isNotEmpty ? conditions.join(' AND ') : null;
    final whereClause = where ?? '1=1';

    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM SyncLog WHERE $whereClause',
      args.isNotEmpty ? args : null,
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// 获取最后同步时间
  Future<DateTime?> getLastSyncTime(
      String userName, String tableName, String syncType) async {
    final maps = await query(
      'SyncVersion',
      where: 'userName = ? AND tableName = ? ',
      whereArgs: [userName, tableName],
      orderBy: 'lastSyncTime DESC',
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return DateTime.parse(maps.first['lastSyncTime'] as String);
    }
    return null;
  }

  /// 清理旧的同步日志
  Future<int> clearOldSyncLogs({int days = 30}) async {
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    return await delete(
      'SyncLog',
      where: 'syncTime < ?',
      whereArgs: [cutoffDate.toIso8601String()],
    );
  }

  /// 获取同步统计信息
  Future<Map<String, dynamic>> getSyncStats({String? userName}) async {
    final db = await database;
    Map<String, dynamic> stats = {};

    // 上传统计
    final uploadResult = await db.rawQuery('''
      SELECT COUNT(*) as count, SUM(recordCount) as total
      FROM SyncLog 
      WHERE syncType = 'Upload' AND status = 'Success'
      ${userName != null ? "AND userName = ?" : ""}
    ''', userName != null ? [userName] : null);

    stats['upload_count'] = Sqflite.firstIntValue(uploadResult) ?? 0;
    stats['upload_records'] = uploadResult.first['total'] ?? 0;

    // 下载统计
    final downloadResult = await db.rawQuery('''
      SELECT COUNT(*) as count, SUM(recordCount) as total
      FROM SyncLog 
      WHERE syncType = 'Download' AND status = 'Success'
      ${userName != null ? "AND userName = ?" : ""}
    ''', userName != null ? [userName] : null);

    stats['download_count'] = Sqflite.firstIntValue(downloadResult) ?? 0;
    stats['download_records'] = downloadResult.first['total'] ?? 0;

    // 失败统计
    final failedResult = await db.rawQuery('''
      SELECT COUNT(*) as count
      FROM SyncLog 
      WHERE status = 'Failed'
      ${userName != null ? "AND userName = ?" : ""}
    ''', userName != null ? [userName] : null);

    stats['failed_count'] = Sqflite.firstIntValue(failedResult) ?? 0;

    // 最后同步时间
    final lastSyncResult = await db.query(
      'SyncLog',
      where: userName != null ? 'userName = ?' : null,
      whereArgs: userName != null ? [userName] : null,
      orderBy: 'syncTime DESC',
      limit: 1,
    );

    if (lastSyncResult.isNotEmpty) {
      stats['last_sync_time'] = lastSyncResult.first['syncTime'];
    }

    return stats;
  }

  /// 清理已标记删除的数据（硬删除）
  Future<Map<String, int>> cleanDeletedData() async {
    final db = await database;
    Map<String, int> result = {};

    final collectionRecords = await db.query(
      'DataCollectionRecord',
      columns: ['uid'],
      where: 'isDeleted = 1',
    );

    for (var record in collectionRecords) {
      await db.delete(
        'DataCollectionPacket',
        where: 'dataCollectionRecordUId = ?',
        whereArgs: [record['uid']],
      );
    }
// 新增：清理 RawDataCollection
    final rawCollectionRecords = await db.query(
      'RawDataCollectionRecord',
      columns: ['uid'],
      where: 'isDeleted = 1',
    );
    for (var record in rawCollectionRecords) {
      await db.delete(
        'RawDataCollectionPacket',
        where: 'rawDataCollectionRecordUId = ?',
        whereArgs: [record['uid']],
      );
    }
    result['RawDataCollectionRecord'] = await db.delete(
      'RawDataCollectionRecord',
      where: 'isDeleted = 1',
    );
    result['DataCollectionPacket'] = await db.delete(
      'DataCollectionPacket',
      where: 'isDeleted = 1',
    );

    result['DataCollectionRecord'] = await db.delete(
      'DataCollectionRecord',
      where: 'isDeleted = 1',
    );

    final inspectionRecords = await db.query(
      'DataInspectionRecord',
      columns: ['uid'],
      where: 'isDeleted = 1',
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
      where: 'isDeleted = 1',
    );

    return result;
  }

  /// 获取数据库统计信息
  Future<Map<String, dynamic>> getDatabaseStats() async {
    final db = await database;
    Map<String, dynamic> stats = {};

    final tables = [
      'DataCollectionRecord',
      'DataCollectionPacket',
      'RawDataCollectionRecord', // 新增
      'RawDataCollectionPacket', // 新增
      'DataInspectionRecord',
      'DataInspectionPoint',
      'DataInspectionPacket',
    ];

    for (var table in tables) {
      final result = await db.rawQuery('SELECT COUNT(*) as count FROM $table');
      stats['${table}_total'] = Sqflite.firstIntValue(result) ?? 0;

      final deletedResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM $table WHERE isDeleted = 1',
      );
      stats['${table}_deleted'] = Sqflite.firstIntValue(deletedResult) ?? 0;
    }

    try {
      Directory documentsDirectory = await getApplicationDocumentsDirectory();
      String path = join(documentsDirectory.path, _dbName);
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

  /// 获取同步摘要（每个表的同步情况）
  Future<List<SyncSummary>> getSyncSummary(String? userName) async {
    final db = await database;
    final summaries = <SyncSummary>[];

    // 定义需要统计的表
    final tables = [
      'DataCollectionRecord',
      'RawDataCollectionRecord',
      'DataInspectionRecord',
    ];

    for (final tableName in tables) {
      try {
        // 1. 获取总记录数
        final userCondition = _buildUserNameCondition(userName);
        final deleteCondition = _buildisDeletedCondition();
        final combined = _combineConditions([userCondition, deleteCondition]);

        final totalResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM $tableName WHERE ${combined.where}',
          combined.args,
        );
        final totalCount = totalResult.first['count'] as int? ?? 0;

        // 2. 获取未同步记录数
        final unsyncedCondition = _combineConditions([
          userCondition,
          deleteCondition,
          QueryCondition(where: 'syncStatus = 0', args: []),
        ]);

        final unsyncedResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM $tableName WHERE ${unsyncedCondition.where}',
          unsyncedCondition.args,
        );
        final newCount = unsyncedResult.first['count'] as int? ?? 0;

        // 3. 获取最后同步时间
        DateTime? lastSyncTime;
        try {
          final syncTimeResult = await db.query(
            'SyncVersion',
            columns: ['syncTime'],
            where: 'tableName = ? AND userName = ?',
            whereArgs: [tableName, userName ?? ''],
            orderBy: 'syncTime DESC',
            limit: 1,
          );

          if (syncTimeResult.isNotEmpty) {
            final timeStr = syncTimeResult.first['syncTime'] as String?;
            if (timeStr != null) {
              lastSyncTime = DateTime.parse(timeStr);
            }
          }
        } catch (e) {
          debugPrint('[AppDatabase] 获取 $tableName 最后同步时间失败: $e');
        }

        // 4. 创建摘要对象
        summaries.add(SyncSummary(
          tableName: tableName,
          totalCount: totalCount,
          newCount: newCount,
          updatedCount: totalCount - newCount,
          deletedCount: 0,
          lastSyncTime: lastSyncTime,
        ));

        debugPrint(
          '[AppDatabase] $tableName 摘要: 总计=$totalCount, 未同步=$newCount, 最后同步=${lastSyncTime ?? "从未"}',
        );
      } catch (e) {
        debugPrint('[AppDatabase] 获取 $tableName 摘要失败: $e');
        // 发生错误时添加空摘要
        summaries.add(SyncSummary(
          tableName: tableName,
          totalCount: 0,
          newCount: 0,
          updatedCount: 0,
          deletedCount: 0,
          lastSyncTime: null,
        ));
      }
    }

    return summaries;
  }

  /// 获取未同步记录数量（用于决定同步策略）
  Future<int> getUnsyncedRecordCount(String tableName) async {
    final db = await database;

    try {
      final result = await db.rawQuery(
        'SELECT COUNT(*) as count FROM $tableName WHERE syncStatus = 0 AND (isDeleted IS NULL OR isDeleted = 0)',
      );

      return result.first['count'] as int? ?? 0;
    } catch (e) {
      debugPrint('[AppDatabase] 获取 $tableName 未同步记录数失败: $e');
      return 0;
    }
  }
  // ==================== 同步版本管理 ====================

  /// 获取表的最后同步时间
  /// 更新表的同步时间
  Future<void> updateSyncVersion({
    required String tableName,
    required String syncType,
    required DateTime syncTime,
    required int recordCount,
    String? userName,
  }) async {
    final existing = await query(
      'SyncVersion',
      where: 'tableName = ? AND syncType = ? AND userName = ?',
      whereArgs: [tableName, syncType, userName ?? ''],
    );

    final entity = SyncVersionEntity(
      uid: existing.isNotEmpty
          ? existing.first['uid'] as String
          : const Uuid().v4(),
      tableName: tableName,
      lastSyncTime: syncTime,
      //syncType: syncType,
      //recordCount: recordCount,
      //userName: userName,
    );

    if (existing.isEmpty) {
      await insert('SyncVersion', entity.toMap(true));
    } else {
      await update(
        'SyncVersion',
        entity.toMap(true),
        where: 'uid = ?',
        whereArgs: [entity.uid],
      );
    }
  }

  /// 获取所有同步版本信息
  Future<List<SyncVersionEntity>> getAllSyncVersions() async {
    final maps = await query('SyncVersion', orderBy: 'updateTime DESC');
    return maps.map((map) => SyncVersionEntity.fromMap(map)).toList();
  }

  /// 执行数据库优化（VACUUM）
  Future<void> vacuumDatabase() async {
    final db = await database;
    await db.execute('VACUUM');
  }

  /// 关闭数据库
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }

  // ==================== 分页获取未同步记录（优化版）====================

  /// 分页获取未同步的数据采集记录（排除指定 UIDs）
  Future<List<DataCollectionRecordEntity>> getUnsyncedCollectionRecordsPaged(
    String? userName, {
    required int page,
    required int pageSize,
    List<String> excludeUids = const [],
  }) async {
    if (userName == null || userName == "") {
      return [];
    }
    final db = await database;

    final userCondition = _buildUserNameCondition(userName);
    final deleteCondition = _buildisDeletedCondition();
    var combined = _combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    // 排除失败多次的记录
    String? whereClause = combined.where;
    List<dynamic> whereArgs = List.from(combined.args);

    if (excludeUids.isNotEmpty) {
      final placeholders = List.filled(excludeUids.length, '?').join(',');
      whereClause = '$whereClause AND uid NOT IN ($placeholders)';
      whereArgs.addAll(excludeUids);
    }

    // 分页查询记录
    final recordMaps = await db.query(
      'DataCollectionRecord',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'createDateTime ASC',
      limit: pageSize,
      offset: page * pageSize,
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 提取所有 record UIDs 并加载 packets
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();
    final placeholders = List.filled(recordUids.length, '?').join(',');
    final packetMaps = await db.query(
      'DataCollectionPacket',
      where:
          'dataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
    );

    // 按 recordUId 分组 packets
    final Map<String, List<DataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['dataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!.add(DataCollectionPacketEntity.fromMap(packetMap));
    }

    // 组装 records 和 packets
    final records = <DataCollectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = DataCollectionRecordEntity.fromMap(recordMap);
      record.packets = packetsMap[record.uid] ?? [];
      records.add(record);
    }

    debugPrint(
        '[AppDatabase] 查询未同步数据采集记录: ${records.length} 条 (page=$page, excludes=${excludeUids.length})');
    return records;
  }

  /// 分页获取未同步的原始数据采集记录
  Future<List<RawDataCollectionRecordEntity>>
      getUnsyncedRawCollectionRecordsPaged(
    String? userName, {
    required int page,
    required int pageSize,
    List<String> excludeUids = const [],
  }) async {
    if (userName == null || userName == "") {
      return [];
    }

    final db = await database;

    final userCondition = _buildUserNameCondition(userName);
    final deleteCondition = _buildisDeletedCondition();
    var combined = _combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    String? whereClause = combined.where;
    List<dynamic> whereArgs = List.from(combined.args);

    if (excludeUids.isNotEmpty) {
      final placeholders = List.filled(excludeUids.length, '?').join(',');
      whereClause = '$whereClause AND uid NOT IN ($placeholders)';
      whereArgs.addAll(excludeUids);
    }

    final recordMaps = await db.query(
      'RawDataCollectionRecord',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'createDateTime ASC',
      limit: pageSize,
      offset: page * pageSize,
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 加载 packets
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();
    final placeholders = List.filled(recordUids.length, '?').join(',');
    final packetMaps = await db.query(
      'RawDataCollectionPacket',
      where:
          'rawDataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
    );

    final Map<String, List<RawDataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['rawDataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!
          .add(RawDataCollectionPacketEntity.fromMap(packetMap));
    }

    final records = <RawDataCollectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = RawDataCollectionRecordEntity.fromMap(recordMap);
      record.packets = packetsMap[record.uid] ?? [];
      records.add(record);
    }

    debugPrint('[AppDatabase] 查询未同步原始数据采集记录: ${records.length} 条 (page=$page)');
    return records;
  }

  /// 分页获取未同步的巡检记录
  Future<List<DataInspectionRecordEntity>> getUnsyncedInspectionRecordsPaged(
    String? userName, {
    required int page,
    required int pageSize,
    List<String> excludeUids = const [],
  }) async {
    if (userName == null || userName == "") {
      return [];
    }
    final db = await database;

    final userCondition = _buildUserNameCondition(userName);
    final deleteCondition = _buildisDeletedCondition();
    var combined = _combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    String? whereClause = combined.where;
    List<dynamic> whereArgs = List.from(combined.args);

    if (excludeUids.isNotEmpty) {
      final placeholders = List.filled(excludeUids.length, '?').join(',');
      whereClause = '$whereClause AND uid NOT IN ($placeholders)';
      whereArgs.addAll(excludeUids);
    }

    final recordMaps = await db.query(
      'DataInspectionRecord',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'inspectionTime ASC',
      limit: pageSize,
      offset: page * pageSize,
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 加载 points 和 packets（三级关联）
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();
    final recordPlaceholders = List.filled(recordUids.length, '?').join(',');

    final pointMaps = await db.query(
      'DataInspectionPoint',
      where:
          'dataInspectionRecordUId IN ($recordPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'pointOrder ASC',
    );

    if (pointMaps.isNotEmpty) {
      final pointUids = pointMaps.map((m) => m['uid'] as String).toList();
      final pointPlaceholders = List.filled(pointUids.length, '?').join(',');

      final packetMaps = await db.query(
        'DataInspectionPacket',
        where:
            'dataInspectionPointUId IN ($pointPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: pointUids,
      );

      // 按 pointUId 分组 packets
      final Map<String, List<DataInspectionPacketEntity>> packetsMap = {};
      for (var packetMap in packetMaps) {
        final pointUid = packetMap['dataInspectionPointUId'] as String;
        packetsMap.putIfAbsent(pointUid, () => []);
        packetsMap[pointUid]!
            .add(DataInspectionPacketEntity.fromMap(packetMap));
      }

      // 按 recordUId 分组 points
      final Map<String, List<DataInspectionPointEntity>> pointsMap = {};
      for (var pointMap in pointMaps) {
        final recordUid = pointMap['dataInspectionRecordUId'] as String;
        final point = DataInspectionPointEntity.fromMap(pointMap);
        point.packets = packetsMap[point.uid] ?? [];
        pointsMap.putIfAbsent(recordUid, () => []);
        pointsMap[recordUid]!.add(point);
      }

      // 组装 records
      final records = <DataInspectionRecordEntity>[];
      for (var recordMap in recordMaps) {
        final record = DataInspectionRecordEntity.fromMap(recordMap);
        record.points = pointsMap[record.uid] ?? [];
        records.add(record);
      }

      debugPrint('[AppDatabase] 查询未同步巡检记录: ${records.length} 条 (page=$page)');
      return records;
    }

    // 没有 points 的情况
    return recordMaps
        .map((m) => DataInspectionRecordEntity.fromMap(m)..points = [])
        .toList();
  }

  // ==================== 批量标记已同步 ====================

  /// 批量标记数据采集记录为已同步

  Future<int> batchMarkCollectionRecordsAsSynced(
      List<UploadResponseId> successRecordUIds) async {
    if (successRecordUIds.isEmpty) return 0;
    final db = await database;
    final now = DateTime.now().toIso8601String();
    int count = 0;
    final batch = db.batch();

    for (final item in successRecordUIds) {
      batch.rawUpdate(
        'UPDATE DataCollectionRecord SET syncStatus = 1, updateDateTime = ? WHERE uid = ? AND version <= ?',
        [now, item.uId, item.version],
      );
    }
    final results = await batch.commit();
    count = results.fold<int>(0, (sum, v) => sum + (v as int? ?? 0));
    debugPrint('[AppDatabase] 批量记录已同步: $count 条');
    return count;
  }

  Future<int> batchMarkRawCollectionRecordsAsSynced(
      List<UploadResponseId> successRecordUIds) async {
    if (successRecordUIds.isEmpty) return 0;
    final db = await database;
    final now = DateTime.now().toIso8601String();
    int count = 0;
    final batch = db.batch();

    for (final item in successRecordUIds) {
      batch.rawUpdate(
        'UPDATE RawDataCollectionRecord SET syncStatus = 1, updateDateTime = ? WHERE uid = ? AND version <= ?',
        [now, item.uId, item.version],
      );
    }
    final results = await batch.commit();
    count = results.fold<int>(0, (sum, v) => sum + (v as int? ?? 0));
    debugPrint('[AppDatabase] 批量记录已同步: $count 条');
    return count;
  }

  /// 批量标记巡检记录为已同步
  Future<int> batchMarkInspectionRecordsAsSynced(
      List<UploadResponseId> successRecordUIds) async {
    if (successRecordUIds.isEmpty) return 0;
    final db = await database;
    final now = DateTime.now().toIso8601String();
    int count = 0;
    final batch = db.batch();

    for (final item in successRecordUIds) {
      batch.rawUpdate(
        'UPDATE DataInspectionRecord SET syncStatus = 1, updateDateTime = ? WHERE uid = ? AND version <= ?',
        [now, item.uId, item.version],
      );
    }
    final results = await batch.commit();
    count = results.fold<int>(0, (sum, v) => sum + (v as int? ?? 0));
    debugPrint('[AppDatabase] 批量标记巡检记录已同步: $count 条');
    return count;
  }
}

/// 查询条件辅助类
class QueryCondition {
  final String? where;
  final List<dynamic> args;

  QueryCondition({
    required this.where,
    required this.args,
  });
}
