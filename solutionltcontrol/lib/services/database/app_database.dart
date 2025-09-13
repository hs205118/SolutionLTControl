import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../../data/entity/data_collection_classification_entity.dart';
import '../../data/entity/data_collection_packet_entity.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_inspection_classification_entity.dart';
import '../../data/entity/data_inspection_packet_entity.dart';
import '../../data/entity/data_inspection_point_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';

part 'app_database.g.dart';

// 数据库主类
@DriftDatabase(
  tables: [
    DataCollectionClassificationEntity,
    DataCollectionRecordEntity,
    DataCollectionPacketEntity,
    DataInspectionClassificationEntity,
    DataInspectionRecordEntity,
    DataInspectionPointEntity,
    DataInspectionPacketEntity,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  // 数据库升级处理
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      // 处理数据库版本升级逻辑
      // 例如：添加新字段、创建新表等
    },
  );

  // ===== 数据收集相关操作 =====

  // 数据收集分类
  Future<List<DataCollectionClassificationEntity>>
  getAllDataCollectionClassifications() =>
      select(dataCollectionClassificationEntity).get();

  Future<int> insertDataCollectionClassification(
    DataCollectionClassificationEntityCompanion entity,
  ) => into(dataCollectionClassificationEntity).insert(entity);

  Future<bool> updateDataCollectionClassification(
    DataCollectionClassificationEntity entity,
  ) => update(dataCollectionClassificationEntity).replace(entity);

  Future<int> deleteDataCollectionClassification(int id) => (delete(
    dataCollectionClassificationEntity,
  )..where((tbl) => tbl.id.equals(id))).go();

  // 数据收集记录
  Future<List<DataCollectionRecordEntity>> getAllDataCollectionRecords() =>
      select(dataCollectionRecordEntity).get();

  Future<int> insertDataCollectionRecord(
    DataCollectionRecordEntityCompanion entity,
  ) => into(dataCollectionRecordEntity).insert(entity);

  Future<bool> updateDataCollectionRecord(DataCollectionRecordEntity entity) =>
      update(dataCollectionRecordEntity).replace(entity);

  Future<int> deleteDataCollectionRecord(int id) => (delete(
    dataCollectionRecordEntity,
  )..where((tbl) => tbl.id.equals(id))).go();

  // 数据收集数据包
  Future<List<DataCollectionPacketEntity>> getAllDataCollectionPackets() =>
      select(dataCollectionPacketEntity).get();

  Future<List<DataCollectionPacketEntity>> getDataCollectionPacketsByRecordUId(
    String recordUId,
  ) => (select(
    dataCollectionPacketEntity,
  )..where((tbl) => tbl.dataCollectionRecordUId.equals(recordUId))).get();

  Future<int> insertDataCollectionPacket(
    DataCollectionPacketEntityCompanion entity,
  ) => into(dataCollectionPacketEntity).insert(entity);

  Future<bool> updateDataCollectionPacket(DataCollectionPacketEntity entity) =>
      update(dataCollectionPacketEntity).replace(entity);

  Future<int> deleteDataCollectionPacket(int id) => (delete(
    dataCollectionPacketEntity,
  )..where((tbl) => tbl.id.equals(id))).go();

  // ===== 数据检查相关操作 =====

  // 数据检查分类
  Future<List<DataInspectionClassificationEntity>>
  getAllDataInspectionClassifications() =>
      select(dataInspectionClassificationEntity).get();

  Future<int> insertDataInspectionClassification(
    DataInspectionClassificationEntityCompanion entity,
  ) => into(dataInspectionClassificationEntity).insert(entity);

  Future<bool> updateDataInspectionClassification(
    DataInspectionClassificationEntity entity,
  ) => update(dataInspectionClassificationEntity).replace(entity);

  Future<int> deleteDataInspectionClassification(int id) => (delete(
    dataInspectionClassificationEntity,
  )..where((tbl) => tbl.id.equals(id))).go();

  // 数据检查记录
  Future<List<DataInspectionRecordEntity>> getAllDataInspectionRecords() =>
      select(dataInspectionRecordEntity).get();

  Future<int> insertDataInspectionRecord(
    DataInspectionRecordEntityCompanion entity,
  ) => into(dataInspectionRecordEntity).insert(entity);

  Future<bool> updateDataInspectionRecord(DataInspectionRecordEntity entity) =>
      update(dataInspectionRecordEntity).replace(entity);

  Future<int> deleteDataInspectionRecord(int id) => (delete(
    dataInspectionRecordEntity,
  )..where((tbl) => tbl.id.equals(id))).go();

  // 数据检查点
  Future<List<DataInspectionPointEntity>> getAllDataInspectionPoints() =>
      select(dataInspectionPointEntity).get();

  Future<List<DataInspectionPointEntity>> getDataInspectionPointsByRecordUId(
    String recordUId,
  ) => (select(
    dataInspectionPointEntity,
  )..where((tbl) => tbl.dataInspectionRecordUId.equals(recordUId))).get();

  Future<int> insertDataInspectionPoint(
    DataInspectionPointEntityCompanion entity,
  ) => into(dataInspectionPointEntity).insert(entity);

  Future<bool> updateDataInspectionPoint(DataInspectionPointEntity entity) =>
      update(dataInspectionPointEntity).replace(entity);

  Future<int> deleteDataInspectionPoint(int id) => (delete(
    dataInspectionPointEntity,
  )..where((tbl) => tbl.id.equals(id))).go();

  // 数据检查数据包
  Future<List<DataInspectionPacketEntity>> getAllDataInspectionPackets() =>
      select(dataInspectionPacketEntity).get();

  Future<List<DataInspectionPacketEntity>> getDataInspectionPacketsByRecordUId(
    String recordUId,
  ) => (select(
    dataInspectionPacketEntity,
  )..where((tbl) => tbl.dataInspectionRecordUId.equals(recordUId))).get();

  Future<int> insertDataInspectionPacket(
    DataInspectionPacketEntityCompanion entity,
  ) => into(dataInspectionPacketEntity).insert(entity);

  Future<bool> updateDataInspectionPacket(DataInspectionPacketEntity entity) =>
      update(dataInspectionPacketEntity).replace(entity);

  Future<int> deleteDataInspectionPacket(int id) => (delete(
    dataInspectionPacketEntity,
  )..where((tbl) => tbl.id.equals(id))).go();

  // ===== 通用查询方法 =====

  // 根据 UID 查找记录（适用于有 uid 字段的表）
  Future<DataCollectionRecordEntity?> getDataCollectionRecordByUId(
    String uid,
  ) => (select(
    dataCollectionRecordEntity,
  )..where((tbl) => tbl.uid.equals(uid))).getSingleOrNull();

  Future<DataInspectionRecordEntity?> getDataInspectionRecordByUId(
    String uid,
  ) => (select(
    dataInspectionRecordEntity,
  )..where((tbl) => tbl.uid.equals(uid))).getSingleOrNull();

  // 软删除相关方法
  Future<int> softDeleteRecord<T extends Table>(
    TableInfo<T, dynamic> table,
    int id,
  ) =>
      (update(table)..where(
            (tbl) =>
                tbl.$columns.firstWhere((col) => col.name == 'id').equals(id),
          ))
          .write({
            table.$columns.firstWhere((col) => col.name == 'is_deleted'): true,
          });

  // 获取未删除的记录
  SimpleSelectStatement<T, R> selectNonDeleted<
    T extends Table,
    R extends DataClass
  >(TableInfo<T, R> table) => select(table)
    ..where(
      (tbl) => tbl.$columns
          .firstWhere((col) => col.name == 'is_deleted')
          .equals(false),
    );
}

// 数据库连接
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'app_database.db'));
    return NativeDatabase.createInBackground(file);
  });
}
