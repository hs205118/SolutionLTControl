import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../../data/entity/data_collection_classifications_entity.dart';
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

  final Uuid _uuid = Uuid();

  // ========== 数据采集分类操作 ==========

  /// 获取用户的所有数据采集分类（树形结构）
  Future<List<DataCollectionClassificationEntity>>
  getDataCollectionClassifications(int userId) {
    return (select(dataCollectionClassificationEntity)
          ..where((t) => t.userId.equals(userId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.order)]))
        .get();
  }

  /// 获取指定父级下的子分类
  Future<List<DataCollectionClassificationEntity>>
  getChildDataCollectionClassifications(int userId, String? parentUId) {
    return (select(dataCollectionClassificationEntity)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.isDeleted.equals(false) &
                (parentUId != null
                    ? t.parentUId.equals(parentUId)
                    : t.parentUId.isNull()),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.order)]))
        .get();
  }

  /// 创建数据采集分类
  Future<int> createDataCollectionClassification({
    required int userId,
    String? parentUId,
    required String name,
    int order = 0,
  }) {
    return into(dataCollectionClassificationEntity).insert(
      DataCollectionClassificationsCompanion(
        uId: Value(_uuid.v4()),
        userId: Value(userId),
        parentUId: Value(parentUId),
        name: Value(name),
        order: Value(order),
      ),
    );
  }

  /// 更新数据采集分类
  Future<bool> updateDataCollectionClassification(
    String uId,
    DataCollectionClassificationsCompanion update,
  ) async {
    final result = await (update(
      dataCollectionClassificationEntity,
    )..where((t) => t.uId.equals(uId))).write(update);
    return result > 0;
  }

  /// 删除数据采集分类（软删除）
  Future<bool> deleteDataCollectionClassification(String uId) async {
    final result =
        await (update(
          dataCollectionClassificationEntity,
        )..where((t) => t.uId.equals(uId))).write(
          const DataCollectionClassificationsCompanion(isDeleted: Value(true)),
        );
    return result > 0;
  }

  // ========== 数据采集记录操作 ==========

  /// 获取指定分类下的采集记录
  Future<List<DataCollectionRecordEntity>> getDataCollectionRecords(
    String classificationUId,
  ) {
    return (select(dataCollectionRecordEntity)
          ..where(
            (t) =>
                t.dataCollectionClassificationUId.equals(classificationUId) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createDateTime)]))
        .get();
  }

  /// 创建数据采集记录
  Future<int> createDataCollectionRecord(String classificationUId) {
    return into(dataCollectionRecordEntity).insert(
      DataCollectionRecordsCompanion(
        uId: Value(_uuid.v4()),
        dataCollectionClassificationUId: Value(classificationUId),
      ),
    );
  }

  /// 删除数据采集记录
  Future<bool> deleteDataCollectionRecord(String uId) async {
    final result =
        await (update(
          dataCollectionRecordEntity,
        )..where((t) => t.uId.equals(uId))).write(
          const DataCollectionRecordsCompanion(isDeleted: Value(true)),
        );
    return result > 0;
  }

  // ========== 数据采集包操作 ==========

  /// 获取指定记录下的采集包数据
  Future<List<DataCollectionPacketEntity>> getDataCollectionPackets(
    int recordId,
  ) {
    return (select(dataCollectionPacketEntity)
          ..where(
            (t) =>
                t.dataCollectionRecordId.equals(recordId) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createDateTime)]))
        .get();
  }

  /// 批量插入采集包数据
  Future<void> insertDataCollectionPackets(
    List<DataCollectionPacketsCompanion> packets,
  ) {
    return batch((batch) {
      for (var packet in packets) {
        batch.insert(
          dataCollectionPacketEntity,
          packet.copyWith(uId: Value(_uuid.v4())),
        );
      }
    });
  }

  /// 创建单个采集包数据
  Future<int> createDataCollectionPacket({
    required int recordId,
    required int mtCode,
    required String mtName,
    required int uniteCode,
    required String uniteName,
    required int decimalPlaces,
    required double value,
  }) {
    return into(dataCollectionPacketEntity).insert(
      DataCollectionPacketsCompanion(
        uId: Value(_uuid.v4()),
        dataCollectionRecordId: Value(recordId),
        mtCode: Value(mtCode),
        mtName: Value(mtName),
        uniteCode: Value(uniteCode),
        uniteName: Value(uniteName),
        decimalPlaces: Value(decimalPlaces),
        value: Value(value),
      ),
    );
  }

  /// 删除采集包数据
  Future<bool> deleteDataCollectionPacket(String uId) async {
    final result =
        await (update(
          dataCollectionPacketEntity,
        )..where((t) => t.uId.equals(uId))).write(
          const DataCollectionPacketsCompanion(isDeleted: Value(true)),
        );
    return result > 0;
  }

  // ========== 数据巡检分类操作 ==========

  /// 获取用户的所有数据巡检分类
  Future<List<DataInspectionClassificationEntity>>
  getDataInspectionClassifications(int userId) {
    return (select(dataInspectionClassificationEntity)
          ..where((t) => t.userId.equals(userId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.order)]))
        .get();
  }

  /// 获取指定父级下的子分类
  Future<List<DataInspectionClassificationEntity>>
  getChildDataInspectionClassifications(int userId, String? parentUId) {
    return (select(dataInspectionClassificationEntity)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.isDeleted.equals(false) &
                (parentUId != null
                    ? t.parentUId.equals(parentUId)
                    : t.parentUId.isNull()),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.order)]))
        .get();
  }

  /// 创建数据巡检分类
  Future<int> createDataInspectionClassification({
    required int userId,
    String? parentUId,
    required String name,
    int order = 0,
  }) {
    return into(dataInspectionClassificationEntity).insert(
      DataInspectionClassificationsCompanion(
        uId: Value(_uuid.v4()),
        userId: Value(userId),
        parentUId: Value(parentUId),
        name: Value(name),
        order: Value(order),
      ),
    );
  }

  /// 更新数据巡检分类
  Future<bool> updateDataInspectionClassification(
    String uId,
    DataInspectionClassificationsCompanion update,
  ) async {
    final result = await (update(
      dataInspectionClassificationEntity,
    )..where((t) => t.uId.equals(uId))).write(update);
    return result > 0;
  }

  /// 删除数据巡检分类
  Future<bool> deleteDataInspectionClassification(String uId) async {
    final result =
        await (update(
          dataInspectionClassificationEntity,
        )..where((t) => t.uId.equals(uId))).write(
          const DataInspectionClassificationsCompanion(isDeleted: Value(true)),
        );
    return result > 0;
  }

  // ========== 数据巡检记录操作 ==========

  /// 获取指定分类下的巡检记录
  Future<List<DataInspectionRecordEntity>> getDataInspectionRecords(
    String classificationUId,
  ) {
    return (select(dataInspectionRecordEntity)
          ..where(
            (t) =>
                t.dataInspectionClassificationUId.equals(classificationUId) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.inspectionTime)]))
        .get();
  }

  /// 创建数据巡检记录
  Future<int> createDataInspectionRecord({
    required String classificationUId,
    List<int>? photo,
    required DateTime inspectionTime,
    String? location,
    String? inspectionPerson,
    required String inspectionName,
    String? inspectionMark,
  }) {
    return into(dataInspectionRecordEntity).insert(
      DataInspectionRecordsCompanion(
        uId: Value(_uuid.v4()),
        dataInspectionClassificationUId: Value(classificationUId),
        photo: Value(photo),
        inspectionTime: Value(inspectionTime),
        location: Value(location),
        inspectionPerson: Value(inspectionPerson),
        inspectionName: Value(inspectionName),
        inspectionMark: Value(inspectionMark),
      ),
    );
  }

  /// 更新巡检记录
  Future<bool> updateDataInspectionRecord(
    String uId,
    DataInspectionRecordsCompanion update,
  ) async {
    final result = await (update(
      dataInspectionRecordEntity,
    )..where((t) => t.uId.equals(uId))).write(update);
    return result > 0;
  }

  /// 删除巡检记录
  Future<bool> deleteDataInspectionRecord(String uId) async {
    final result =
        await (update(
          dataInspectionRecordEntity,
        )..where((t) => t.uId.equals(uId))).write(
          const DataInspectionRecordsCompanion(isDeleted: Value(true)),
        );
    return result > 0;
  }

  // ========== 数据巡检测试点操作 ==========

  /// 获取指定巡检记录下的测试点
  Future<List<DataInspectionPointEntity>> getDataInspectionPoints(
    String recordUId,
  ) {
    return (select(dataInspectionPointEntity)
          ..where(
            (t) =>
                t.dataInspectionRecordUId.equals(recordUId) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.pointOrder)]))
        .get();
  }

  /// 创建测试点
  Future<int> createDataInspectionPoint({
    required String recordUId,
    required String pointName,
    String? pointMark,
    int pointOrder = 0,
  }) {
    return into(dataInspectionPointEntity).insert(
      DataInspectionPointsCompanion(
        uId: Value(_uuid.v4()),
        dataInspectionRecordUId: Value(recordUId),
        pointName: Value(pointName),
        pointMark: Value(pointMark),
        pointOrder: Value(pointOrder),
      ),
    );
  }

  /// 批量插入测试点
  Future<void> insertDataInspectionPoints(
    List<DataInspectionPointsCompanion> points,
  ) {
    return batch((batch) {
      for (var point in points) {
        batch.insert(
          dataInspectionPointEntity,
          point.copyWith(uId: Value(_uuid.v4())),
        );
      }
    });
  }

  /// 更新测试点
  Future<bool> updateDataInspectionPoint(
    String uId,
    DataInspectionPointsCompanion update,
  ) async {
    final result = await (update(
      dataInspectionPointEntity,
    )..where((t) => t.uId.equals(uId))).write(update);
    return result > 0;
  }

  /// 删除测试点
  Future<bool> deleteDataInspectionPoint(String uId) async {
    final result =
        await (update(dataInspectionPointEntity)
              ..where((t) => t.uId.equals(uId)))
            .write(const DataInspectionPointsCompanion(isDeleted: Value(true)));
    return result > 0;
  }

  // ========== 数据巡检包操作 ==========

  /// 获取指定记录下的巡检包数据
  Future<List<DataInspectionPacketEntity>> getDataInspectionPackets(
    int recordId,
  ) {
    return (select(dataInspectionPacketEntity)
          ..where(
            (t) =>
                t.dataCollectionRecordId.equals(recordId) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createDateTime)]))
        .get();
  }

  /// 创建巡检包数据
  Future<int> createDataInspectionPacket({
    required int recordId,
    required int mtCode,
    required String mtName,
    required int uniteCode,
    required String uniteName,
    required int decimalPlaces,
    required double value,
  }) {
    return into(dataInspectionPacketEntity).insert(
      DataInspectionPacketsCompanion(
        uId: Value(_uuid.v4()),
        dataCollectionRecordId: Value(recordId),
        mtCode: Value(mtCode),
        mtName: Value(mtName),
        uniteCode: Value(uniteCode),
        uniteName: Value(uniteName),
        decimalPlaces: Value(decimalPlaces),
        value: Value(value),
      ),
    );
  }

  /// 批量插入巡检包数据
  Future<void> insertDataInspectionPackets(
    List<DataInspectionPacketsCompanion> packets,
  ) {
    return batch((batch) {
      for (var packet in packets) {
        batch.insert(
          dataInspectionPacketEntity,
          packet.copyWith(uId: Value(_uuid.v4())),
        );
      }
    });
  }

  /// 删除巡检包数据
  Future<bool> deleteDataInspectionPacket(String uId) async {
    final result =
        await (update(
          dataInspectionPacketEntity,
        )..where((t) => t.uId.equals(uId))).write(
          const DataInspectionPacketsCompanion(isDeleted: Value(true)),
        );
    return result > 0;
  }

  // ========== 复杂查询操作 ==========

  /// 获取完整的采集记录（包含包数据）
  Future<Map<DataCollectionRecordEntity, List<DataCollectionPacket>>>
  getCompleteCollectionRecord(String recordUId) async {
    final record =
        await (select(dataCollectionRecordEntity)..where(
              (t) => t.uId.equals(recordUId) & t.isDeleted.equals(false),
            ))
            .getSingleOrNull();

    if (record == null) return {};

    final packets = await getDataCollectionPackets(record.id);
    return {record: packets};
  }

  /// 获取完整的巡检记录（包含测试点和包数据）
  Future<Map<String, dynamic>> getCompleteInspectionRecord(
    String recordUId,
  ) async {
    final record =
        await (select(dataInspectionRecordEntity)..where(
              (t) => t.uId.equals(recordUId) & t.isDeleted.equals(false),
            ))
            .getSingleOrNull();

    if (record == null) return {};

    final points = await getDataInspectionPoints(recordUId);
    final packets = await getDataInspectionPackets(record.id);

    return {'record': record, 'points': points, 'packets': packets};
  }

  /// 统计分类下的记录数量
  Future<int> getCollectionRecordCount(String classificationUId) async {
    final count =
        await (selectOnly(dataCollectionRecordEntity)
              ..addColumns([dataCollectionRecordEntity.id.count()])
              ..where(
                dataCollectionRecordEntity.dataCollectionClassificationUId
                        .equals(classificationUId) &
                    dataCollectionRecordEntity.isDeleted.equals(false),
              ))
            .getSingle();
    return count.read(dataCollectionRecordEntity.id.count()) ?? 0;
  }

  /// 统计巡检分类下的记录数量
  Future<int> getInspectionRecordCount(String classificationUId) async {
    final count =
        await (selectOnly(dataInspectionRecordEntity)
              ..addColumns([dataInspectionRecordEntity.id.count()])
              ..where(
                dataInspectionRecordEntity.dataInspectionClassificationUId
                        .equals(classificationUId) &
                    dataInspectionRecordEntity.isDeleted.equals(false),
              ))
            .getSingle();
    return count.read(dataInspectionRecordEntity.id.count()) ?? 0;
  }
}

// 数据库连接配置
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'app_database.db'));
    return NativeDatabase(file);
  });
}
