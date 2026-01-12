// lib/services/database/database_base.dart
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Base class for database initialization and management
mixin DatabaseTableHelper {
  String dbName = 'SolutionLTControlDB260112.db';
  static Database? _database;

  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    // Initialize database factory for different platforms
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    Directory documentsDirectory = await getApplicationDocumentsDirectory();
    String path = join(documentsDirectory.path, dbName);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createTables,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _createTables(Database db, int version) async {
    // Create DataCollectionRecord table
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
        userCode TEXT,
        dataStatus INTEGER DEFAULT 0,
        syncStatus INTEGER DEFAULT 0
      )
    ''');

    // Create DataCollectionPacket table
    await db.execute('''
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
        uniteName TEXT,
      )
    ''');

    // Create RawDataCollectionRecord table
    await db.execute('''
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

    // Create DataInspectionRecord table
    await db.execute('''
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

    // Create DataInspectionPacket table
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

    // Create SyncLog table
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
        userCode TEXT,
        deviceId TEXT,
        durationMs INTEGER,
        details TEXT
      )
    ''');

    // Create SyncVersion table
    await db.execute('''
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
    await db.execute('''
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

    // Create indexes
    await _createIndexes(db);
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
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    debugPrint(
        '[DatabaseBase] Upgrading database from v$oldVersion to v$newVersion');

    if (oldVersion < 2) {
      // Add upgrade logic here if needed
    }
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
        where: 'userCode IS NULL AND (isDeleted IS NULL OR isDeleted = 0)',
      );
      totalTransferred += collectionCount;

// 新增：转移原始数据采集记录
      final rawCollectionCount = await txn.update(
        'RawDataCollectionRecord',
        {
          'userCode': userCode,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where: 'userCode IS NULL AND (isDeleted IS NULL OR isDeleted = 0)',
      );
      totalTransferred += rawCollectionCount;

      // 转移巡检记录
      final inspectionCount = await txn.update(
        'DataInspectionRecord',
        {
          'userCode': userCode,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        where: 'userCode IS NULL AND (isDeleted IS NULL OR isDeleted = 0)',
      );
      totalTransferred += inspectionCount;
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
