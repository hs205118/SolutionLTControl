// lib/services/database/database_base.dart
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:solutionltcontrol/core/utils/log.dart';

/// Base class for database initialization and management
mixin DatabaseTableHelper {
  String dbName = 'SolutionLTControlDB260115.db';
  static Database? _database;

  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    Log.i('[Database] 开始初始化数据库...');

    // Initialize database factory for different platforms
    final platform = Platform.operatingSystem;
    Log.i('[Database] 当前平台: $platform');

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      Log.i('[Database] 已初始化 FFI 数据库工厂');
    }

    //Directory documentsDirectory = await getApplicationDocumentsDirectory();
    //String path = join(documentsDirectory.path, dbName);
    String path = join(await getDatabasesPath(), dbName);
    Log.i('[Database] 数据库路径: $path');

    try {
      final db = await openDatabase(
        path,
        version: 11,
        onCreate: _createTables,
        onUpgrade: _onUpgrade,
      );
      Log.i('[Database] ✅ 数据库打开成功');
      return db;
    } catch (e, stack) {
      Log.e('[Database] ❌ 数据库打开失败', error: e, stackTrace: stack);
      rethrow;
    }
  }

  Future<void> _createTables(Database db, int version) async {
    Log.i('[Database] 开始创建数据库表 (版本: $version)...');
    int successCount = 0;
    int failCount = 0;
    List<String> failedTables = [];

    // 辅助方法：创建表并记录结果
    Future<void> createTable(String tableName, String sql) async {
      try {
        await db.execute(sql);
        successCount++;
        Log.d('[Database] ✅ 表 $tableName 创建成功');
      } catch (e) {
        failCount++;
        failedTables.add(tableName);
        Log.e('[Database] ❌ 表 $tableName 创建失败', error: e);
      }
    }

    // Create DataCollectionRecord table
    await createTable('DataCollectionRecord', '''
      CREATE TABLE DataCollectionRecord(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        showName TEXT,
        mtCode INTEGER,
        mtName TEXT,
        userCode TEXT,
        dataStatus INTEGER DEFAULT 0,
        syncStatus INTEGER DEFAULT 0
      )
    ''');

    // Create DataCollectionPacket table
    await createTable('DataCollectionPacket', '''
      CREATE TABLE DataCollectionPacket(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        decimalPlaces INTEGER,
        value REAL,
        dataCollectionRecordUId TEXT,
        uniteCode INTEGER,
        uniteName TEXT
      )
    ''');

    // Create RawDataCollectionRecord table
    await createTable('RawDataCollectionRecord', '''
      CREATE TABLE RawDataCollectionRecord(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        showName TEXT,
        userCode TEXT,
        dataStatus INTEGER DEFAULT 0,
        syncStatus INTEGER DEFAULT 0
      )
    ''');

    // Create RawDataCollectionPacket table
    await createTable('RawDataCollectionPacket', '''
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

    // Create DataInspectionRecord table
    await createTable('DataInspectionRecord', '''
      CREATE TABLE DataInspectionRecord(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        userCode TEXT,
        photo BLOB,
        inspectionTime TEXT,
        location TEXT,
        inspectionPerson TEXT,
        inspectionName TEXT,
        inspectionMark TEXT,
        dataStatus INTEGER DEFAULT 0,
        syncStatus INTEGER DEFAULT 0
      )
    ''');

    // Create DataInspectionPoint table
    await createTable('DataInspectionPoint', '''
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

    // Create DataInspectionPacket table
    await createTable('DataInspectionPacket', '''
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

    // Create SyncLog table
    await createTable('SyncLog', '''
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
        userCode TEXT,
        deviceId TEXT,
        durationMs INTEGER,
        details TEXT
      )
    ''');

    // Create SyncVersion table
    await createTable('SyncVersion', '''
      CREATE TABLE SyncVersion(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        tableName TEXT,
        lastSyncTime TEXT,
        userCode TEXT,
        syncType TEXT
      )
    ''');

    // Create DataDeletedRecord table
    await createTable('DataDeletedRecord', '''
      CREATE TABLE DataDeletedRecord(
        uid TEXT PRIMARY KEY,
        createDateTime TEXT,
        updateDateTime TEXT,
        isDeleted INTEGER DEFAULT 0,
        version INTEGER DEFAULT 0,
        userCode TEXT,
        dataStatus INTEGER DEFAULT 0,
        syncStatus INTEGER DEFAULT 0,
        recordUid TEXT,
        tableName TEXT
      )
    ''');

    // Create MonitorBoardLocalRelayConfig table
    await createTable('MonitorBoardLocalRelayConfig', '''
      CREATE TABLE MonitorBoardLocalRelayConfig(
        id TEXT PRIMARY KEY,
        name TEXT,
        serverDeviceId TEXT,
        syncToServer INTEGER DEFAULT 0,
        createdAt TEXT,
        connectionName TEXT,
        relayType TEXT DEFAULT 'local_virtual',
        totalPackets INTEGER DEFAULT 0,
        lastValue TEXT,
        lastDataTime TEXT,
        connectionId TEXT,
        lastParsedDeviceCode INTEGER,
        lastParsedDeviceName TEXT,
        localReceiving INTEGER DEFAULT 0,
        nameConfigured INTEGER DEFAULT 1,
        syncBlocked INTEGER DEFAULT 0,
        syncBlockedReason TEXT,
        connectionMac TEXT,
        serverActivated INTEGER DEFAULT 0,
        measurementStatus TEXT DEFAULT 'idle',
        activeReportId TEXT,
        activeStartedAt TEXT,
        deviceScope TEXT DEFAULT 'local',
        userCode TEXT
      )
    ''');

    // Create MonitorBoardLocalRelayPacket table
    await createTable('MonitorBoardLocalRelayPacket', '''
      CREATE TABLE MonitorBoardLocalRelayPacket(
        id TEXT PRIMARY KEY,
        configId TEXT,
        rawPayloadHex TEXT,
        parsedValue REAL,
        showValue TEXT,
        deviceCode INTEGER,
        unitCode INTEGER,
        decimalPlaces INTEGER,
        measuredAt TEXT,
        syncStatus TEXT DEFAULT 'pending',
        retryCount INTEGER DEFAULT 0,
        lastError TEXT,
        reportId TEXT
      )
    ''');

    await createTable('MonitorBoardLocalRelayReport', '''
      CREATE TABLE MonitorBoardLocalRelayReport(
        id TEXT PRIMARY KEY,
        configId TEXT,
        reportName TEXT,
        startedAt TEXT,
        endedAt TEXT,
        packetCount INTEGER DEFAULT 0,
        minValue REAL,
        maxValue REAL,
        avgValue REAL,
        syncStatus TEXT DEFAULT 'local',
        lastError TEXT,
        createdAt TEXT
      )
    ''');

    await createTable('ServerReportCache', '''
      CREATE TABLE ServerReportCache(
        cacheKey TEXT PRIMARY KEY,
        userCode TEXT NOT NULL,
        category TEXT NOT NULL,
        serverId TEXT NOT NULL,
        version TEXT,
        title TEXT,
        reportTime TEXT,
        updatedAt TEXT,
        summaryJson TEXT NOT NULL,
        detailJson TEXT NOT NULL,
        cachedAt TEXT NOT NULL
      )
    ''');

    // Output creation result summary
    Log.i('[Database] 表创建完成: 成功 $successCount 个, 失败 $failCount 个');
    if (failedTables.isNotEmpty) {
      Log.e('[Database] 创建失败的表: ${failedTables.join(", ")}');
    }

    // Create indexes
    Log.i('[Database] 开始创建索引...');
    try {
      await _createIndexes(db);
      Log.i('[Database] ✅ 索引创建完成');
    } catch (e) {
      Log.e('[Database] ❌ 索引创建失败', error: e);
    }

    // 验证表是否创建成功
    await _verifyTables(db);
  }

  /// 验证数据库表是否创建成功
  Future<void> _verifyTables(Database db) async {
    Log.i('[Database] 验证数据库表...');
    try {
      final result = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
      );
      final tables = result.map((e) => e['name'] as String).toList();
      Log.i('[Database] 数据库中的表 (${tables.length}个): ${tables.join(", ")}');

      // 预期的表列表
      const expectedTables = [
        'DataCollectionRecord',
        'DataCollectionPacket',
        'RawDataCollectionRecord',
        'RawDataCollectionPacket',
        'DataInspectionRecord',
        'DataInspectionPoint',
        'DataInspectionPacket',
        'SyncLog',
        'SyncVersion',
        'DataDeletedRecord',
        'MonitorBoardLocalRelayConfig',
        'MonitorBoardLocalRelayPacket',
        'MonitorBoardLocalRelayReport',
        'ServerReportCache',
      ];

      final missingTables =
          expectedTables.where((t) => !tables.contains(t)).toList();
      if (missingTables.isEmpty) {
        Log.i('[Database] ✅ 所有预期的表都已创建成功');
      } else {
        Log.e('[Database] ❌ 缺少的表: ${missingTables.join(", ")}');
      }
    } catch (e) {
      Log.e('[Database] 验证表失败', error: e);
    }
  }

  Future<void> _createIndexes(Database db) async {
    // DataCollectionRecord indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_record_time 
      ON DataCollectionRecord(createDateTime DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_record_user 
      ON DataCollectionRecord(userCode)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_record_sync 
      ON DataCollectionRecord(syncStatus)
    ''');

    // DataCollectionPacket indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_collection_packet_record 
      ON DataCollectionPacket(dataCollectionRecordUId)
    ''');

    // RawDataCollectionRecord indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_raw_collection_record_time 
      ON RawDataCollectionRecord(createDateTime DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_raw_collection_record_user 
      ON RawDataCollectionRecord(userCode)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_raw_collection_record_sync 
      ON RawDataCollectionRecord(syncStatus)
    ''');

    // RawDataCollectionPacket indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_raw_collection_packet_record 
      ON RawDataCollectionPacket(rawDataCollectionRecordUId)
    ''');

    // DataInspectionRecord indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_time 
      ON DataInspectionRecord(inspectionTime DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_user 
      ON DataInspectionRecord(userCode)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_record_sync 
      ON DataInspectionRecord(syncStatus)
    ''');

    // DataInspectionPoint indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_point_record 
      ON DataInspectionPoint(dataInspectionRecordUId)
    ''');

    // DataInspectionPacket indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_inspection_packet_point 
      ON DataInspectionPacket(dataInspectionPointUId)
    ''');

    // SyncLog indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sync_log_time 
      ON SyncLog(syncTime DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sync_log_user 
      ON SyncLog(userCode)
    ''');

    // SyncVersion indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sync_version_table 
      ON SyncVersion(tableName)
    ''');

    // DataDeletedRecord indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_deleted_record_sync 
      ON DataDeletedRecord(syncStatus)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_deleted_record_user 
      ON DataDeletedRecord(userCode)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_deleted_record_table 
      ON DataDeletedRecord(tableName)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_deleted_record_uid 
      ON DataDeletedRecord(recordUid)
    ''');
    // Monitor board local relay indexes
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_monitor_local_packet_config
      ON MonitorBoardLocalRelayPacket(configId)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_monitor_local_packet_sync
      ON MonitorBoardLocalRelayPacket(syncStatus)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_monitor_local_packet_time
      ON MonitorBoardLocalRelayPacket(measuredAt DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_monitor_local_packet_report
      ON MonitorBoardLocalRelayPacket(reportId)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_monitor_local_report_config
      ON MonitorBoardLocalRelayReport(configId)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_monitor_local_report_sync
      ON MonitorBoardLocalRelayReport(syncStatus)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_monitor_local_config_user
      ON MonitorBoardLocalRelayConfig(userCode)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_monitor_local_config_scope
      ON MonitorBoardLocalRelayConfig(deviceScope)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_server_report_cache_user_category
      ON ServerReportCache(userCode, category, reportTime DESC)
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_server_report_cache_identity
      ON ServerReportCache(userCode, category, serverId)
    ''');
  }

  Future<void> _addColumnIfNotExists(
    Database db,
    String tableName,
    String columnName,
    String columnDefinition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($tableName)');
    final exists = columns.any((column) => column['name'] == columnName);
    if (exists) return;
    await db.execute(
      'ALTER TABLE $tableName ADD COLUMN $columnName $columnDefinition',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    Log.i('[Database] 升级数据库: v$oldVersion -> v$newVersion');

    if (oldVersion < 2) {
      // Add upgrade logic here if needed
      Log.i('[Database] 执行 v1 -> v2 升级逻辑');
    }

    if (oldVersion < 3) {
      Log.i('[Database] 执行 v2 -> v3 数据看板本地中转表升级逻辑');
      await db.execute("""
        CREATE TABLE IF NOT EXISTS MonitorBoardLocalRelayConfig(
          id TEXT PRIMARY KEY,
          name TEXT,
          serverDeviceId TEXT,
          syncToServer INTEGER DEFAULT 0,
          createdAt TEXT,
          connectionName TEXT,
          relayType TEXT DEFAULT 'local_virtual',
          totalPackets INTEGER DEFAULT 0,
          lastValue TEXT,
          lastDataTime TEXT,
          connectionId TEXT,
          lastParsedDeviceCode INTEGER,
          lastParsedDeviceName TEXT,
          localReceiving INTEGER DEFAULT 0
        )
      """);
      await db.execute("""
        CREATE TABLE IF NOT EXISTS MonitorBoardLocalRelayPacket(
          id TEXT PRIMARY KEY,
          configId TEXT,
          rawPayloadHex TEXT,
          parsedValue REAL,
          showValue TEXT,
          deviceCode INTEGER,
          unitCode INTEGER,
          decimalPlaces INTEGER,
          measuredAt TEXT,
        syncStatus TEXT DEFAULT 'pending',
        retryCount INTEGER DEFAULT 0,
        lastError TEXT,
        reportId TEXT
      )
    """);
      await db.execute("""
        CREATE TABLE IF NOT EXISTS MonitorBoardLocalRelayReport(
          id TEXT PRIMARY KEY,
          configId TEXT,
          reportName TEXT,
          startedAt TEXT,
          endedAt TEXT,
          packetCount INTEGER DEFAULT 0,
          minValue REAL,
          maxValue REAL,
          avgValue REAL,
          syncStatus TEXT DEFAULT 'local',
          lastError TEXT,
          createdAt TEXT
        )
      """);
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_monitor_local_packet_config
        ON MonitorBoardLocalRelayPacket(configId)
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_monitor_local_packet_sync
        ON MonitorBoardLocalRelayPacket(syncStatus)
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_monitor_local_packet_time
        ON MonitorBoardLocalRelayPacket(measuredAt DESC)
      ''');
    }

    if (oldVersion < 4) {
      Log.i('[Database] 执行 v3 -> v4 本地中转表新增字段升级逻辑');
      await db.execute(
        "ALTER TABLE MonitorBoardLocalRelayConfig ADD COLUMN nameConfigured INTEGER DEFAULT 1",
      );
      await db.execute(
        "ALTER TABLE MonitorBoardLocalRelayConfig ADD COLUMN syncBlocked INTEGER DEFAULT 0",
      );
      await db.execute(
        "ALTER TABLE MonitorBoardLocalRelayConfig ADD COLUMN syncBlockedReason TEXT",
      );
      await db.execute(
        "ALTER TABLE MonitorBoardLocalRelayConfig ADD COLUMN connectionMac TEXT",
      );
      await db.execute(
        "ALTER TABLE MonitorBoardLocalRelayConfig ADD COLUMN serverActivated INTEGER DEFAULT 0",
      );
    }

    if (oldVersion < 6) {
      Log.i('[Database] 执行 v5 -> v6 本地中转服务端激活状态字段升级逻辑');
      await _addColumnIfNotExists(
        db,
        'MonitorBoardLocalRelayConfig',
        'serverActivated',
        'INTEGER DEFAULT 0',
      );
    }

    if (oldVersion < 7) {
      Log.i('[Database] 执行 v6 -> v7 本地连接测量会话状态字段升级逻辑');
      await _addColumnIfNotExists(
        db,
        'MonitorBoardLocalRelayConfig',
        'measurementStatus',
        "TEXT DEFAULT 'idle'",
      );
      await _addColumnIfNotExists(
        db,
        'MonitorBoardLocalRelayConfig',
        'activeReportId',
        'TEXT',
      );
      await _addColumnIfNotExists(
        db,
        'MonitorBoardLocalRelayConfig',
        'activeStartedAt',
        'TEXT',
      );
    }

    if (oldVersion < 8) {
      Log.i('[Database] 执行 v7 -> v8 本地连接最近解析设备名称字段升级逻辑');
      await _addColumnIfNotExists(
        db,
        'MonitorBoardLocalRelayConfig',
        'lastParsedDeviceCode',
        'INTEGER',
      );
      await _addColumnIfNotExists(
        db,
        'MonitorBoardLocalRelayConfig',
        'lastParsedDeviceName',
        'TEXT',
      );
    }

    if (oldVersion < 9) {
      Log.i('[Database] 鎵ц v8 -> v9 鏈湴鐪嬫澘閰嶇疆鐢ㄦ埛闅旂瀛楁鍗囩骇');
      await _addColumnIfNotExists(
        db,
        'MonitorBoardLocalRelayConfig',
        'userCode',
        'TEXT',
      );
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_monitor_local_config_user
        ON MonitorBoardLocalRelayConfig(userCode)
      ''');
    }

    if (oldVersion < 10) {
      Log.i('[Database] 执行 v9 -> v10 本地看板配置来源隔离字段升级逻辑');
      await _addColumnIfNotExists(
        db,
        'MonitorBoardLocalRelayConfig',
        'deviceScope',
        "TEXT DEFAULT 'local'",
      );
      await db.execute("""
        UPDATE MonitorBoardLocalRelayConfig
        SET deviceScope = 'remote'
        WHERE serverDeviceId IS NOT NULL
          AND serverDeviceId <> ''
          AND syncToServer = 1
          AND (connectionId IS NULL OR connectionId = '')
          AND (connectionName IS NULL OR connectionName = '')
          AND nameConfigured = 1
      """);
      await db.execute("""
        UPDATE MonitorBoardLocalRelayConfig
        SET deviceScope = 'local'
        WHERE deviceScope IS NULL OR deviceScope = ''
      """);
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_monitor_local_config_scope
        ON MonitorBoardLocalRelayConfig(deviceScope)
      ''');
    }

    if (oldVersion < 11) {
      Log.i('[Database] 执行 v10 -> v11 服务器报告独立缓存表升级逻辑');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS ServerReportCache(
          cacheKey TEXT PRIMARY KEY,
          userCode TEXT NOT NULL,
          category TEXT NOT NULL,
          serverId TEXT NOT NULL,
          version TEXT,
          title TEXT,
          reportTime TEXT,
          updatedAt TEXT,
          summaryJson TEXT NOT NULL,
          detailJson TEXT NOT NULL,
          cachedAt TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_server_report_cache_user_category
        ON ServerReportCache(userCode, category, reportTime DESC)
      ''');
      await db.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS idx_server_report_cache_identity
        ON ServerReportCache(userCode, category, serverId)
      ''');
    }

    if (oldVersion < 5) {
      Log.i('[Database] 执行 v4 -> v5 数据看板测量报告升级逻辑');
      await db.execute("""
        CREATE TABLE IF NOT EXISTS MonitorBoardLocalRelayReport(
          id TEXT PRIMARY KEY,
          configId TEXT,
          reportName TEXT,
          startedAt TEXT,
          endedAt TEXT,
          packetCount INTEGER DEFAULT 0,
          minValue REAL,
          maxValue REAL,
          avgValue REAL,
          syncStatus TEXT DEFAULT 'local',
          lastError TEXT,
          createdAt TEXT
        )
      """);
      try {
        await db.execute(
          "ALTER TABLE MonitorBoardLocalRelayPacket ADD COLUMN reportId TEXT",
        );
      } catch (_) {}
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_monitor_local_packet_report
        ON MonitorBoardLocalRelayPacket(reportId)
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_monitor_local_report_config
        ON MonitorBoardLocalRelayReport(configId)
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_monitor_local_report_sync
        ON MonitorBoardLocalRelayReport(syncStatus)
      ''');
    }

    Log.i('[Database] ✅ 数据库升级完成');
  }

  /// Generic insert method
  Future<int> insert(String tableName, Map<String, dynamic> data) async {
    final db = await database;
    return await db.insert(tableName, data,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Generic query method
  Future<List<Map<String, dynamic>>> query(
    String tableName, {
    String? where,
    List<String>? columns,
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

  /// Generic update method
  Future<int> update(
    String tableName,
    Map<String, dynamic> data, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final db = await database;
    return await db.update(tableName, data, where: where, whereArgs: whereArgs);
  }

  /// Generic delete method
  Future<int> delete(
    String tableName, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final db = await database;
    return await db.delete(tableName, where: where, whereArgs: whereArgs);
  }

  /// 用户登录时，将未登录用户（uuserCode为空）的数据转移到当前用户
  Future<int> transferAnonymousDataToUser(String userCode) async {
    if (userCode.isEmpty) {
      //throw ArgumentError('userCode 不能为空');
      return 0;
    }

    final db = await database;
    int totalTransferred = 0;

    await db.transaction((txn) async {
      // 转移数据采集记录
      final collectionCount = await txn.update(
        'DataCollectionRecord',
        {
          'userCode': userCode,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where:
            "(userCode IS NULL OR userCode = '') AND (isDeleted IS NULL OR isDeleted = 0)",
      );
      totalTransferred += collectionCount;

// 新增：转移原始数据采集记录
      final rawCollectionCount = await txn.update(
        'RawDataCollectionRecord',
        {
          'userCode': userCode,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where:
            "(userCode IS NULL OR userCode = '') AND (isDeleted IS NULL OR isDeleted = 0)",
      );
      totalTransferred += rawCollectionCount;

      // 转移巡检记录
      final inspectionCount = await txn.update(
        'DataInspectionRecord',
        {
          'userCode': userCode,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where:
            "(userCode IS NULL OR userCode = '') AND (isDeleted IS NULL OR isDeleted = 0)",
      );
      totalTransferred += inspectionCount;

      final deletedCount = await txn.update(
        'DataDeletedRecord',
        {
          'userCode': userCode,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where: "userCode IS NULL OR userCode = ''",
      );
      totalTransferred += deletedCount;

      final localRelayCount = await txn.update(
        'MonitorBoardLocalRelayConfig',
        {'userCode': userCode},
        where: "userCode IS NULL OR userCode = ''",
      );
      totalTransferred += localRelayCount;
    });

    debugPrint('已将 $totalTransferred 条匿名记录转移到用户: $userCode');
    return totalTransferred;
  }

  /// 关闭数据库
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}
