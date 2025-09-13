// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $DataCollectionClassificationEntityTable
    extends DataCollectionClassificationEntity
    with
        TableInfo<
          $DataCollectionClassificationEntityTable,
          DataCollectionClassificationEntity
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DataCollectionClassificationEntityTable(
    this.attachedDatabase, [
    this._alias,
  ]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parentUIdMeta = const VerificationMeta(
    'parentUId',
  );
  @override
  late final GeneratedColumn<String> parentUId = GeneratedColumn<String>(
    'parent_u_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _orderMeta = const VerificationMeta('order');
  @override
  late final GeneratedColumn<int> order = GeneratedColumn<int>(
    'order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createDateTimeMeta = const VerificationMeta(
    'createDateTime',
  );
  @override
  late final GeneratedColumn<DateTime> createDateTime =
      GeneratedColumn<DateTime>(
        'create_date_time',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
        defaultValue: currentDateAndTime,
      );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    parentUId,
    name,
    order,
    id,
    uid,
    createDateTime,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'data_collection_classification_entity';
  @override
  VerificationContext validateIntegrity(
    Insertable<DataCollectionClassificationEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('parent_u_id')) {
      context.handle(
        _parentUIdMeta,
        parentUId.isAcceptableOrUnknown(data['parent_u_id']!, _parentUIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('order')) {
      context.handle(
        _orderMeta,
        order.isAcceptableOrUnknown(data['order']!, _orderMeta),
      );
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    if (data.containsKey('create_date_time')) {
      context.handle(
        _createDateTimeMeta,
        createDateTime.isAcceptableOrUnknown(
          data['create_date_time']!,
          _createDateTimeMeta,
        ),
      );
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DataCollectionClassificationEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DataCollectionClassificationEntity(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}user_id'],
      )!,
      parentUId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_u_id'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      order: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}order'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      createDateTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}create_date_time'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $DataCollectionClassificationEntityTable createAlias(String alias) {
    return $DataCollectionClassificationEntityTable(attachedDatabase, alias);
  }
}

class DataCollectionClassificationEntity extends DataClass
    implements Insertable<DataCollectionClassificationEntity> {
  final int userId;
  final String? parentUId;
  final String name;
  final int order;
  final int id;
  final String uid;
  final DateTime createDateTime;
  final bool isDeleted;
  const DataCollectionClassificationEntity({
    required this.userId,
    this.parentUId,
    required this.name,
    required this.order,
    required this.id,
    required this.uid,
    required this.createDateTime,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<int>(userId);
    if (!nullToAbsent || parentUId != null) {
      map['parent_u_id'] = Variable<String>(parentUId);
    }
    map['name'] = Variable<String>(name);
    map['order'] = Variable<int>(order);
    map['id'] = Variable<int>(id);
    map['uid'] = Variable<String>(uid);
    map['create_date_time'] = Variable<DateTime>(createDateTime);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  DataCollectionClassificationEntityCompanion toCompanion(bool nullToAbsent) {
    return DataCollectionClassificationEntityCompanion(
      userId: Value(userId),
      parentUId: parentUId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentUId),
      name: Value(name),
      order: Value(order),
      id: Value(id),
      uid: Value(uid),
      createDateTime: Value(createDateTime),
      isDeleted: Value(isDeleted),
    );
  }

  factory DataCollectionClassificationEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DataCollectionClassificationEntity(
      userId: serializer.fromJson<int>(json['userId']),
      parentUId: serializer.fromJson<String?>(json['parentUId']),
      name: serializer.fromJson<String>(json['name']),
      order: serializer.fromJson<int>(json['order']),
      id: serializer.fromJson<int>(json['id']),
      uid: serializer.fromJson<String>(json['uid']),
      createDateTime: serializer.fromJson<DateTime>(json['createDateTime']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'userId': serializer.toJson<int>(userId),
      'parentUId': serializer.toJson<String?>(parentUId),
      'name': serializer.toJson<String>(name),
      'order': serializer.toJson<int>(order),
      'id': serializer.toJson<int>(id),
      'uid': serializer.toJson<String>(uid),
      'createDateTime': serializer.toJson<DateTime>(createDateTime),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  DataCollectionClassificationEntity copyWith({
    int? userId,
    Value<String?> parentUId = const Value.absent(),
    String? name,
    int? order,
    int? id,
    String? uid,
    DateTime? createDateTime,
    bool? isDeleted,
  }) => DataCollectionClassificationEntity(
    userId: userId ?? this.userId,
    parentUId: parentUId.present ? parentUId.value : this.parentUId,
    name: name ?? this.name,
    order: order ?? this.order,
    id: id ?? this.id,
    uid: uid ?? this.uid,
    createDateTime: createDateTime ?? this.createDateTime,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  DataCollectionClassificationEntity copyWithCompanion(
    DataCollectionClassificationEntityCompanion data,
  ) {
    return DataCollectionClassificationEntity(
      userId: data.userId.present ? data.userId.value : this.userId,
      parentUId: data.parentUId.present ? data.parentUId.value : this.parentUId,
      name: data.name.present ? data.name.value : this.name,
      order: data.order.present ? data.order.value : this.order,
      id: data.id.present ? data.id.value : this.id,
      uid: data.uid.present ? data.uid.value : this.uid,
      createDateTime: data.createDateTime.present
          ? data.createDateTime.value
          : this.createDateTime,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DataCollectionClassificationEntity(')
          ..write('userId: $userId, ')
          ..write('parentUId: $parentUId, ')
          ..write('name: $name, ')
          ..write('order: $order, ')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    userId,
    parentUId,
    name,
    order,
    id,
    uid,
    createDateTime,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DataCollectionClassificationEntity &&
          other.userId == this.userId &&
          other.parentUId == this.parentUId &&
          other.name == this.name &&
          other.order == this.order &&
          other.id == this.id &&
          other.uid == this.uid &&
          other.createDateTime == this.createDateTime &&
          other.isDeleted == this.isDeleted);
}

class DataCollectionClassificationEntityCompanion
    extends UpdateCompanion<DataCollectionClassificationEntity> {
  final Value<int> userId;
  final Value<String?> parentUId;
  final Value<String> name;
  final Value<int> order;
  final Value<int> id;
  final Value<String> uid;
  final Value<DateTime> createDateTime;
  final Value<bool> isDeleted;
  const DataCollectionClassificationEntityCompanion({
    this.userId = const Value.absent(),
    this.parentUId = const Value.absent(),
    this.name = const Value.absent(),
    this.order = const Value.absent(),
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
  });
  DataCollectionClassificationEntityCompanion.insert({
    required int userId,
    this.parentUId = const Value.absent(),
    required String name,
    this.order = const Value.absent(),
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
  }) : userId = Value(userId),
       name = Value(name);
  static Insertable<DataCollectionClassificationEntity> custom({
    Expression<int>? userId,
    Expression<String>? parentUId,
    Expression<String>? name,
    Expression<int>? order,
    Expression<int>? id,
    Expression<String>? uid,
    Expression<DateTime>? createDateTime,
    Expression<bool>? isDeleted,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (parentUId != null) 'parent_u_id': parentUId,
      if (name != null) 'name': name,
      if (order != null) 'order': order,
      if (id != null) 'id': id,
      if (uid != null) 'uid': uid,
      if (createDateTime != null) 'create_date_time': createDateTime,
      if (isDeleted != null) 'is_deleted': isDeleted,
    });
  }

  DataCollectionClassificationEntityCompanion copyWith({
    Value<int>? userId,
    Value<String?>? parentUId,
    Value<String>? name,
    Value<int>? order,
    Value<int>? id,
    Value<String>? uid,
    Value<DateTime>? createDateTime,
    Value<bool>? isDeleted,
  }) {
    return DataCollectionClassificationEntityCompanion(
      userId: userId ?? this.userId,
      parentUId: parentUId ?? this.parentUId,
      name: name ?? this.name,
      order: order ?? this.order,
      id: id ?? this.id,
      uid: uid ?? this.uid,
      createDateTime: createDateTime ?? this.createDateTime,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (parentUId.present) {
      map['parent_u_id'] = Variable<String>(parentUId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (order.present) {
      map['order'] = Variable<int>(order.value);
    }
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (createDateTime.present) {
      map['create_date_time'] = Variable<DateTime>(createDateTime.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DataCollectionClassificationEntityCompanion(')
          ..write('userId: $userId, ')
          ..write('parentUId: $parentUId, ')
          ..write('name: $name, ')
          ..write('order: $order, ')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }
}

class $DataCollectionRecordEntityTable extends DataCollectionRecordEntity
    with
        TableInfo<
          $DataCollectionRecordEntityTable,
          DataCollectionRecordEntity
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DataCollectionRecordEntityTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createDateTimeMeta = const VerificationMeta(
    'createDateTime',
  );
  @override
  late final GeneratedColumn<DateTime> createDateTime =
      GeneratedColumn<DateTime>(
        'create_date_time',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
        defaultValue: currentDateAndTime,
      );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _dataCollectionClassificationUIdMeta =
      const VerificationMeta('dataCollectionClassificationUId');
  @override
  late final GeneratedColumn<String> dataCollectionClassificationUId =
      GeneratedColumn<String>(
        'data_collection_classification_u_id',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    uid,
    createDateTime,
    isDeleted,
    dataCollectionClassificationUId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'data_collection_record_entity';
  @override
  VerificationContext validateIntegrity(
    Insertable<DataCollectionRecordEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    if (data.containsKey('create_date_time')) {
      context.handle(
        _createDateTimeMeta,
        createDateTime.isAcceptableOrUnknown(
          data['create_date_time']!,
          _createDateTimeMeta,
        ),
      );
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    if (data.containsKey('data_collection_classification_u_id')) {
      context.handle(
        _dataCollectionClassificationUIdMeta,
        dataCollectionClassificationUId.isAcceptableOrUnknown(
          data['data_collection_classification_u_id']!,
          _dataCollectionClassificationUIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_dataCollectionClassificationUIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DataCollectionRecordEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DataCollectionRecordEntity(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      createDateTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}create_date_time'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
      dataCollectionClassificationUId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}data_collection_classification_u_id'],
      )!,
    );
  }

  @override
  $DataCollectionRecordEntityTable createAlias(String alias) {
    return $DataCollectionRecordEntityTable(attachedDatabase, alias);
  }
}

class DataCollectionRecordEntity extends DataClass
    implements Insertable<DataCollectionRecordEntity> {
  final int id;
  final String uid;
  final DateTime createDateTime;
  final bool isDeleted;
  final String dataCollectionClassificationUId;
  const DataCollectionRecordEntity({
    required this.id,
    required this.uid,
    required this.createDateTime,
    required this.isDeleted,
    required this.dataCollectionClassificationUId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['uid'] = Variable<String>(uid);
    map['create_date_time'] = Variable<DateTime>(createDateTime);
    map['is_deleted'] = Variable<bool>(isDeleted);
    map['data_collection_classification_u_id'] = Variable<String>(
      dataCollectionClassificationUId,
    );
    return map;
  }

  DataCollectionRecordEntityCompanion toCompanion(bool nullToAbsent) {
    return DataCollectionRecordEntityCompanion(
      id: Value(id),
      uid: Value(uid),
      createDateTime: Value(createDateTime),
      isDeleted: Value(isDeleted),
      dataCollectionClassificationUId: Value(dataCollectionClassificationUId),
    );
  }

  factory DataCollectionRecordEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DataCollectionRecordEntity(
      id: serializer.fromJson<int>(json['id']),
      uid: serializer.fromJson<String>(json['uid']),
      createDateTime: serializer.fromJson<DateTime>(json['createDateTime']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
      dataCollectionClassificationUId: serializer.fromJson<String>(
        json['dataCollectionClassificationUId'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'uid': serializer.toJson<String>(uid),
      'createDateTime': serializer.toJson<DateTime>(createDateTime),
      'isDeleted': serializer.toJson<bool>(isDeleted),
      'dataCollectionClassificationUId': serializer.toJson<String>(
        dataCollectionClassificationUId,
      ),
    };
  }

  DataCollectionRecordEntity copyWith({
    int? id,
    String? uid,
    DateTime? createDateTime,
    bool? isDeleted,
    String? dataCollectionClassificationUId,
  }) => DataCollectionRecordEntity(
    id: id ?? this.id,
    uid: uid ?? this.uid,
    createDateTime: createDateTime ?? this.createDateTime,
    isDeleted: isDeleted ?? this.isDeleted,
    dataCollectionClassificationUId:
        dataCollectionClassificationUId ?? this.dataCollectionClassificationUId,
  );
  DataCollectionRecordEntity copyWithCompanion(
    DataCollectionRecordEntityCompanion data,
  ) {
    return DataCollectionRecordEntity(
      id: data.id.present ? data.id.value : this.id,
      uid: data.uid.present ? data.uid.value : this.uid,
      createDateTime: data.createDateTime.present
          ? data.createDateTime.value
          : this.createDateTime,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
      dataCollectionClassificationUId:
          data.dataCollectionClassificationUId.present
          ? data.dataCollectionClassificationUId.value
          : this.dataCollectionClassificationUId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DataCollectionRecordEntity(')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write(
            'dataCollectionClassificationUId: $dataCollectionClassificationUId',
          )
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    uid,
    createDateTime,
    isDeleted,
    dataCollectionClassificationUId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DataCollectionRecordEntity &&
          other.id == this.id &&
          other.uid == this.uid &&
          other.createDateTime == this.createDateTime &&
          other.isDeleted == this.isDeleted &&
          other.dataCollectionClassificationUId ==
              this.dataCollectionClassificationUId);
}

class DataCollectionRecordEntityCompanion
    extends UpdateCompanion<DataCollectionRecordEntity> {
  final Value<int> id;
  final Value<String> uid;
  final Value<DateTime> createDateTime;
  final Value<bool> isDeleted;
  final Value<String> dataCollectionClassificationUId;
  const DataCollectionRecordEntityCompanion({
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.dataCollectionClassificationUId = const Value.absent(),
  });
  DataCollectionRecordEntityCompanion.insert({
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    required String dataCollectionClassificationUId,
  }) : dataCollectionClassificationUId = Value(dataCollectionClassificationUId);
  static Insertable<DataCollectionRecordEntity> custom({
    Expression<int>? id,
    Expression<String>? uid,
    Expression<DateTime>? createDateTime,
    Expression<bool>? isDeleted,
    Expression<String>? dataCollectionClassificationUId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (uid != null) 'uid': uid,
      if (createDateTime != null) 'create_date_time': createDateTime,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (dataCollectionClassificationUId != null)
        'data_collection_classification_u_id': dataCollectionClassificationUId,
    });
  }

  DataCollectionRecordEntityCompanion copyWith({
    Value<int>? id,
    Value<String>? uid,
    Value<DateTime>? createDateTime,
    Value<bool>? isDeleted,
    Value<String>? dataCollectionClassificationUId,
  }) {
    return DataCollectionRecordEntityCompanion(
      id: id ?? this.id,
      uid: uid ?? this.uid,
      createDateTime: createDateTime ?? this.createDateTime,
      isDeleted: isDeleted ?? this.isDeleted,
      dataCollectionClassificationUId:
          dataCollectionClassificationUId ??
          this.dataCollectionClassificationUId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (createDateTime.present) {
      map['create_date_time'] = Variable<DateTime>(createDateTime.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (dataCollectionClassificationUId.present) {
      map['data_collection_classification_u_id'] = Variable<String>(
        dataCollectionClassificationUId.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DataCollectionRecordEntityCompanion(')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write(
            'dataCollectionClassificationUId: $dataCollectionClassificationUId',
          )
          ..write(')'))
        .toString();
  }
}

class $DataCollectionPacketEntityTable extends DataCollectionPacketEntity
    with
        TableInfo<
          $DataCollectionPacketEntityTable,
          DataCollectionPacketEntity
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DataCollectionPacketEntityTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _mtCodeMeta = const VerificationMeta('mtCode');
  @override
  late final GeneratedColumn<int> mtCode = GeneratedColumn<int>(
    'mt_code',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mtNameMeta = const VerificationMeta('mtName');
  @override
  late final GeneratedColumn<String> mtName = GeneratedColumn<String>(
    'mt_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uniteCodeMeta = const VerificationMeta(
    'uniteCode',
  );
  @override
  late final GeneratedColumn<int> uniteCode = GeneratedColumn<int>(
    'unite_code',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uniteNameMeta = const VerificationMeta(
    'uniteName',
  );
  @override
  late final GeneratedColumn<String> uniteName = GeneratedColumn<String>(
    'unite_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _decimalPlacesMeta = const VerificationMeta(
    'decimalPlaces',
  );
  @override
  late final GeneratedColumn<int> decimalPlaces = GeneratedColumn<int>(
    'decimal_places',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<double> value = GeneratedColumn<double>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createDateTimeMeta = const VerificationMeta(
    'createDateTime',
  );
  @override
  late final GeneratedColumn<DateTime> createDateTime =
      GeneratedColumn<DateTime>(
        'create_date_time',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
        defaultValue: currentDateAndTime,
      );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _dataCollectionRecordUIdMeta =
      const VerificationMeta('dataCollectionRecordUId');
  @override
  late final GeneratedColumn<String> dataCollectionRecordUId =
      GeneratedColumn<String>(
        'data_collection_record_u_id',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  @override
  List<GeneratedColumn> get $columns => [
    mtCode,
    mtName,
    uniteCode,
    uniteName,
    decimalPlaces,
    value,
    id,
    uid,
    createDateTime,
    isDeleted,
    dataCollectionRecordUId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'data_collection_packet_entity';
  @override
  VerificationContext validateIntegrity(
    Insertable<DataCollectionPacketEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('mt_code')) {
      context.handle(
        _mtCodeMeta,
        mtCode.isAcceptableOrUnknown(data['mt_code']!, _mtCodeMeta),
      );
    } else if (isInserting) {
      context.missing(_mtCodeMeta);
    }
    if (data.containsKey('mt_name')) {
      context.handle(
        _mtNameMeta,
        mtName.isAcceptableOrUnknown(data['mt_name']!, _mtNameMeta),
      );
    } else if (isInserting) {
      context.missing(_mtNameMeta);
    }
    if (data.containsKey('unite_code')) {
      context.handle(
        _uniteCodeMeta,
        uniteCode.isAcceptableOrUnknown(data['unite_code']!, _uniteCodeMeta),
      );
    } else if (isInserting) {
      context.missing(_uniteCodeMeta);
    }
    if (data.containsKey('unite_name')) {
      context.handle(
        _uniteNameMeta,
        uniteName.isAcceptableOrUnknown(data['unite_name']!, _uniteNameMeta),
      );
    } else if (isInserting) {
      context.missing(_uniteNameMeta);
    }
    if (data.containsKey('decimal_places')) {
      context.handle(
        _decimalPlacesMeta,
        decimalPlaces.isAcceptableOrUnknown(
          data['decimal_places']!,
          _decimalPlacesMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_decimalPlacesMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    if (data.containsKey('create_date_time')) {
      context.handle(
        _createDateTimeMeta,
        createDateTime.isAcceptableOrUnknown(
          data['create_date_time']!,
          _createDateTimeMeta,
        ),
      );
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    if (data.containsKey('data_collection_record_u_id')) {
      context.handle(
        _dataCollectionRecordUIdMeta,
        dataCollectionRecordUId.isAcceptableOrUnknown(
          data['data_collection_record_u_id']!,
          _dataCollectionRecordUIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_dataCollectionRecordUIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DataCollectionPacketEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DataCollectionPacketEntity(
      mtCode: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}mt_code'],
      )!,
      mtName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mt_name'],
      )!,
      uniteCode: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unite_code'],
      )!,
      uniteName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unite_name'],
      )!,
      decimalPlaces: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}decimal_places'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}value'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      createDateTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}create_date_time'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
      dataCollectionRecordUId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}data_collection_record_u_id'],
      )!,
    );
  }

  @override
  $DataCollectionPacketEntityTable createAlias(String alias) {
    return $DataCollectionPacketEntityTable(attachedDatabase, alias);
  }
}

class DataCollectionPacketEntity extends DataClass
    implements Insertable<DataCollectionPacketEntity> {
  final int mtCode;
  final String mtName;
  final int uniteCode;
  final String uniteName;
  final int decimalPlaces;
  final double value;
  final int id;
  final String uid;
  final DateTime createDateTime;
  final bool isDeleted;
  final String dataCollectionRecordUId;
  const DataCollectionPacketEntity({
    required this.mtCode,
    required this.mtName,
    required this.uniteCode,
    required this.uniteName,
    required this.decimalPlaces,
    required this.value,
    required this.id,
    required this.uid,
    required this.createDateTime,
    required this.isDeleted,
    required this.dataCollectionRecordUId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['mt_code'] = Variable<int>(mtCode);
    map['mt_name'] = Variable<String>(mtName);
    map['unite_code'] = Variable<int>(uniteCode);
    map['unite_name'] = Variable<String>(uniteName);
    map['decimal_places'] = Variable<int>(decimalPlaces);
    map['value'] = Variable<double>(value);
    map['id'] = Variable<int>(id);
    map['uid'] = Variable<String>(uid);
    map['create_date_time'] = Variable<DateTime>(createDateTime);
    map['is_deleted'] = Variable<bool>(isDeleted);
    map['data_collection_record_u_id'] = Variable<String>(
      dataCollectionRecordUId,
    );
    return map;
  }

  DataCollectionPacketEntityCompanion toCompanion(bool nullToAbsent) {
    return DataCollectionPacketEntityCompanion(
      mtCode: Value(mtCode),
      mtName: Value(mtName),
      uniteCode: Value(uniteCode),
      uniteName: Value(uniteName),
      decimalPlaces: Value(decimalPlaces),
      value: Value(value),
      id: Value(id),
      uid: Value(uid),
      createDateTime: Value(createDateTime),
      isDeleted: Value(isDeleted),
      dataCollectionRecordUId: Value(dataCollectionRecordUId),
    );
  }

  factory DataCollectionPacketEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DataCollectionPacketEntity(
      mtCode: serializer.fromJson<int>(json['mtCode']),
      mtName: serializer.fromJson<String>(json['mtName']),
      uniteCode: serializer.fromJson<int>(json['uniteCode']),
      uniteName: serializer.fromJson<String>(json['uniteName']),
      decimalPlaces: serializer.fromJson<int>(json['decimalPlaces']),
      value: serializer.fromJson<double>(json['value']),
      id: serializer.fromJson<int>(json['id']),
      uid: serializer.fromJson<String>(json['uid']),
      createDateTime: serializer.fromJson<DateTime>(json['createDateTime']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
      dataCollectionRecordUId: serializer.fromJson<String>(
        json['dataCollectionRecordUId'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'mtCode': serializer.toJson<int>(mtCode),
      'mtName': serializer.toJson<String>(mtName),
      'uniteCode': serializer.toJson<int>(uniteCode),
      'uniteName': serializer.toJson<String>(uniteName),
      'decimalPlaces': serializer.toJson<int>(decimalPlaces),
      'value': serializer.toJson<double>(value),
      'id': serializer.toJson<int>(id),
      'uid': serializer.toJson<String>(uid),
      'createDateTime': serializer.toJson<DateTime>(createDateTime),
      'isDeleted': serializer.toJson<bool>(isDeleted),
      'dataCollectionRecordUId': serializer.toJson<String>(
        dataCollectionRecordUId,
      ),
    };
  }

  DataCollectionPacketEntity copyWith({
    int? mtCode,
    String? mtName,
    int? uniteCode,
    String? uniteName,
    int? decimalPlaces,
    double? value,
    int? id,
    String? uid,
    DateTime? createDateTime,
    bool? isDeleted,
    String? dataCollectionRecordUId,
  }) => DataCollectionPacketEntity(
    mtCode: mtCode ?? this.mtCode,
    mtName: mtName ?? this.mtName,
    uniteCode: uniteCode ?? this.uniteCode,
    uniteName: uniteName ?? this.uniteName,
    decimalPlaces: decimalPlaces ?? this.decimalPlaces,
    value: value ?? this.value,
    id: id ?? this.id,
    uid: uid ?? this.uid,
    createDateTime: createDateTime ?? this.createDateTime,
    isDeleted: isDeleted ?? this.isDeleted,
    dataCollectionRecordUId:
        dataCollectionRecordUId ?? this.dataCollectionRecordUId,
  );
  DataCollectionPacketEntity copyWithCompanion(
    DataCollectionPacketEntityCompanion data,
  ) {
    return DataCollectionPacketEntity(
      mtCode: data.mtCode.present ? data.mtCode.value : this.mtCode,
      mtName: data.mtName.present ? data.mtName.value : this.mtName,
      uniteCode: data.uniteCode.present ? data.uniteCode.value : this.uniteCode,
      uniteName: data.uniteName.present ? data.uniteName.value : this.uniteName,
      decimalPlaces: data.decimalPlaces.present
          ? data.decimalPlaces.value
          : this.decimalPlaces,
      value: data.value.present ? data.value.value : this.value,
      id: data.id.present ? data.id.value : this.id,
      uid: data.uid.present ? data.uid.value : this.uid,
      createDateTime: data.createDateTime.present
          ? data.createDateTime.value
          : this.createDateTime,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
      dataCollectionRecordUId: data.dataCollectionRecordUId.present
          ? data.dataCollectionRecordUId.value
          : this.dataCollectionRecordUId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DataCollectionPacketEntity(')
          ..write('mtCode: $mtCode, ')
          ..write('mtName: $mtName, ')
          ..write('uniteCode: $uniteCode, ')
          ..write('uniteName: $uniteName, ')
          ..write('decimalPlaces: $decimalPlaces, ')
          ..write('value: $value, ')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('dataCollectionRecordUId: $dataCollectionRecordUId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    mtCode,
    mtName,
    uniteCode,
    uniteName,
    decimalPlaces,
    value,
    id,
    uid,
    createDateTime,
    isDeleted,
    dataCollectionRecordUId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DataCollectionPacketEntity &&
          other.mtCode == this.mtCode &&
          other.mtName == this.mtName &&
          other.uniteCode == this.uniteCode &&
          other.uniteName == this.uniteName &&
          other.decimalPlaces == this.decimalPlaces &&
          other.value == this.value &&
          other.id == this.id &&
          other.uid == this.uid &&
          other.createDateTime == this.createDateTime &&
          other.isDeleted == this.isDeleted &&
          other.dataCollectionRecordUId == this.dataCollectionRecordUId);
}

class DataCollectionPacketEntityCompanion
    extends UpdateCompanion<DataCollectionPacketEntity> {
  final Value<int> mtCode;
  final Value<String> mtName;
  final Value<int> uniteCode;
  final Value<String> uniteName;
  final Value<int> decimalPlaces;
  final Value<double> value;
  final Value<int> id;
  final Value<String> uid;
  final Value<DateTime> createDateTime;
  final Value<bool> isDeleted;
  final Value<String> dataCollectionRecordUId;
  const DataCollectionPacketEntityCompanion({
    this.mtCode = const Value.absent(),
    this.mtName = const Value.absent(),
    this.uniteCode = const Value.absent(),
    this.uniteName = const Value.absent(),
    this.decimalPlaces = const Value.absent(),
    this.value = const Value.absent(),
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.dataCollectionRecordUId = const Value.absent(),
  });
  DataCollectionPacketEntityCompanion.insert({
    required int mtCode,
    required String mtName,
    required int uniteCode,
    required String uniteName,
    required int decimalPlaces,
    required double value,
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    required String dataCollectionRecordUId,
  }) : mtCode = Value(mtCode),
       mtName = Value(mtName),
       uniteCode = Value(uniteCode),
       uniteName = Value(uniteName),
       decimalPlaces = Value(decimalPlaces),
       value = Value(value),
       dataCollectionRecordUId = Value(dataCollectionRecordUId);
  static Insertable<DataCollectionPacketEntity> custom({
    Expression<int>? mtCode,
    Expression<String>? mtName,
    Expression<int>? uniteCode,
    Expression<String>? uniteName,
    Expression<int>? decimalPlaces,
    Expression<double>? value,
    Expression<int>? id,
    Expression<String>? uid,
    Expression<DateTime>? createDateTime,
    Expression<bool>? isDeleted,
    Expression<String>? dataCollectionRecordUId,
  }) {
    return RawValuesInsertable({
      if (mtCode != null) 'mt_code': mtCode,
      if (mtName != null) 'mt_name': mtName,
      if (uniteCode != null) 'unite_code': uniteCode,
      if (uniteName != null) 'unite_name': uniteName,
      if (decimalPlaces != null) 'decimal_places': decimalPlaces,
      if (value != null) 'value': value,
      if (id != null) 'id': id,
      if (uid != null) 'uid': uid,
      if (createDateTime != null) 'create_date_time': createDateTime,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (dataCollectionRecordUId != null)
        'data_collection_record_u_id': dataCollectionRecordUId,
    });
  }

  DataCollectionPacketEntityCompanion copyWith({
    Value<int>? mtCode,
    Value<String>? mtName,
    Value<int>? uniteCode,
    Value<String>? uniteName,
    Value<int>? decimalPlaces,
    Value<double>? value,
    Value<int>? id,
    Value<String>? uid,
    Value<DateTime>? createDateTime,
    Value<bool>? isDeleted,
    Value<String>? dataCollectionRecordUId,
  }) {
    return DataCollectionPacketEntityCompanion(
      mtCode: mtCode ?? this.mtCode,
      mtName: mtName ?? this.mtName,
      uniteCode: uniteCode ?? this.uniteCode,
      uniteName: uniteName ?? this.uniteName,
      decimalPlaces: decimalPlaces ?? this.decimalPlaces,
      value: value ?? this.value,
      id: id ?? this.id,
      uid: uid ?? this.uid,
      createDateTime: createDateTime ?? this.createDateTime,
      isDeleted: isDeleted ?? this.isDeleted,
      dataCollectionRecordUId:
          dataCollectionRecordUId ?? this.dataCollectionRecordUId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (mtCode.present) {
      map['mt_code'] = Variable<int>(mtCode.value);
    }
    if (mtName.present) {
      map['mt_name'] = Variable<String>(mtName.value);
    }
    if (uniteCode.present) {
      map['unite_code'] = Variable<int>(uniteCode.value);
    }
    if (uniteName.present) {
      map['unite_name'] = Variable<String>(uniteName.value);
    }
    if (decimalPlaces.present) {
      map['decimal_places'] = Variable<int>(decimalPlaces.value);
    }
    if (value.present) {
      map['value'] = Variable<double>(value.value);
    }
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (createDateTime.present) {
      map['create_date_time'] = Variable<DateTime>(createDateTime.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (dataCollectionRecordUId.present) {
      map['data_collection_record_u_id'] = Variable<String>(
        dataCollectionRecordUId.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DataCollectionPacketEntityCompanion(')
          ..write('mtCode: $mtCode, ')
          ..write('mtName: $mtName, ')
          ..write('uniteCode: $uniteCode, ')
          ..write('uniteName: $uniteName, ')
          ..write('decimalPlaces: $decimalPlaces, ')
          ..write('value: $value, ')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('dataCollectionRecordUId: $dataCollectionRecordUId')
          ..write(')'))
        .toString();
  }
}

class $DataInspectionClassificationEntityTable
    extends DataInspectionClassificationEntity
    with
        TableInfo<
          $DataInspectionClassificationEntityTable,
          DataInspectionClassificationEntity
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DataInspectionClassificationEntityTable(
    this.attachedDatabase, [
    this._alias,
  ]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parentUIdMeta = const VerificationMeta(
    'parentUId',
  );
  @override
  late final GeneratedColumn<String> parentUId = GeneratedColumn<String>(
    'parent_u_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _orderMeta = const VerificationMeta('order');
  @override
  late final GeneratedColumn<int> order = GeneratedColumn<int>(
    'order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createDateTimeMeta = const VerificationMeta(
    'createDateTime',
  );
  @override
  late final GeneratedColumn<DateTime> createDateTime =
      GeneratedColumn<DateTime>(
        'create_date_time',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
        defaultValue: currentDateAndTime,
      );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    parentUId,
    name,
    order,
    id,
    uid,
    createDateTime,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'data_inspection_classification_entity';
  @override
  VerificationContext validateIntegrity(
    Insertable<DataInspectionClassificationEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('parent_u_id')) {
      context.handle(
        _parentUIdMeta,
        parentUId.isAcceptableOrUnknown(data['parent_u_id']!, _parentUIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('order')) {
      context.handle(
        _orderMeta,
        order.isAcceptableOrUnknown(data['order']!, _orderMeta),
      );
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    if (data.containsKey('create_date_time')) {
      context.handle(
        _createDateTimeMeta,
        createDateTime.isAcceptableOrUnknown(
          data['create_date_time']!,
          _createDateTimeMeta,
        ),
      );
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DataInspectionClassificationEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DataInspectionClassificationEntity(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}user_id'],
      )!,
      parentUId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_u_id'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      order: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}order'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      createDateTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}create_date_time'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $DataInspectionClassificationEntityTable createAlias(String alias) {
    return $DataInspectionClassificationEntityTable(attachedDatabase, alias);
  }
}

class DataInspectionClassificationEntity extends DataClass
    implements Insertable<DataInspectionClassificationEntity> {
  final int userId;
  final String? parentUId;
  final String name;
  final int order;
  final int id;
  final String uid;
  final DateTime createDateTime;
  final bool isDeleted;
  const DataInspectionClassificationEntity({
    required this.userId,
    this.parentUId,
    required this.name,
    required this.order,
    required this.id,
    required this.uid,
    required this.createDateTime,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<int>(userId);
    if (!nullToAbsent || parentUId != null) {
      map['parent_u_id'] = Variable<String>(parentUId);
    }
    map['name'] = Variable<String>(name);
    map['order'] = Variable<int>(order);
    map['id'] = Variable<int>(id);
    map['uid'] = Variable<String>(uid);
    map['create_date_time'] = Variable<DateTime>(createDateTime);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  DataInspectionClassificationEntityCompanion toCompanion(bool nullToAbsent) {
    return DataInspectionClassificationEntityCompanion(
      userId: Value(userId),
      parentUId: parentUId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentUId),
      name: Value(name),
      order: Value(order),
      id: Value(id),
      uid: Value(uid),
      createDateTime: Value(createDateTime),
      isDeleted: Value(isDeleted),
    );
  }

  factory DataInspectionClassificationEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DataInspectionClassificationEntity(
      userId: serializer.fromJson<int>(json['userId']),
      parentUId: serializer.fromJson<String?>(json['parentUId']),
      name: serializer.fromJson<String>(json['name']),
      order: serializer.fromJson<int>(json['order']),
      id: serializer.fromJson<int>(json['id']),
      uid: serializer.fromJson<String>(json['uid']),
      createDateTime: serializer.fromJson<DateTime>(json['createDateTime']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'userId': serializer.toJson<int>(userId),
      'parentUId': serializer.toJson<String?>(parentUId),
      'name': serializer.toJson<String>(name),
      'order': serializer.toJson<int>(order),
      'id': serializer.toJson<int>(id),
      'uid': serializer.toJson<String>(uid),
      'createDateTime': serializer.toJson<DateTime>(createDateTime),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  DataInspectionClassificationEntity copyWith({
    int? userId,
    Value<String?> parentUId = const Value.absent(),
    String? name,
    int? order,
    int? id,
    String? uid,
    DateTime? createDateTime,
    bool? isDeleted,
  }) => DataInspectionClassificationEntity(
    userId: userId ?? this.userId,
    parentUId: parentUId.present ? parentUId.value : this.parentUId,
    name: name ?? this.name,
    order: order ?? this.order,
    id: id ?? this.id,
    uid: uid ?? this.uid,
    createDateTime: createDateTime ?? this.createDateTime,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  DataInspectionClassificationEntity copyWithCompanion(
    DataInspectionClassificationEntityCompanion data,
  ) {
    return DataInspectionClassificationEntity(
      userId: data.userId.present ? data.userId.value : this.userId,
      parentUId: data.parentUId.present ? data.parentUId.value : this.parentUId,
      name: data.name.present ? data.name.value : this.name,
      order: data.order.present ? data.order.value : this.order,
      id: data.id.present ? data.id.value : this.id,
      uid: data.uid.present ? data.uid.value : this.uid,
      createDateTime: data.createDateTime.present
          ? data.createDateTime.value
          : this.createDateTime,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DataInspectionClassificationEntity(')
          ..write('userId: $userId, ')
          ..write('parentUId: $parentUId, ')
          ..write('name: $name, ')
          ..write('order: $order, ')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    userId,
    parentUId,
    name,
    order,
    id,
    uid,
    createDateTime,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DataInspectionClassificationEntity &&
          other.userId == this.userId &&
          other.parentUId == this.parentUId &&
          other.name == this.name &&
          other.order == this.order &&
          other.id == this.id &&
          other.uid == this.uid &&
          other.createDateTime == this.createDateTime &&
          other.isDeleted == this.isDeleted);
}

class DataInspectionClassificationEntityCompanion
    extends UpdateCompanion<DataInspectionClassificationEntity> {
  final Value<int> userId;
  final Value<String?> parentUId;
  final Value<String> name;
  final Value<int> order;
  final Value<int> id;
  final Value<String> uid;
  final Value<DateTime> createDateTime;
  final Value<bool> isDeleted;
  const DataInspectionClassificationEntityCompanion({
    this.userId = const Value.absent(),
    this.parentUId = const Value.absent(),
    this.name = const Value.absent(),
    this.order = const Value.absent(),
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
  });
  DataInspectionClassificationEntityCompanion.insert({
    required int userId,
    this.parentUId = const Value.absent(),
    required String name,
    this.order = const Value.absent(),
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
  }) : userId = Value(userId),
       name = Value(name);
  static Insertable<DataInspectionClassificationEntity> custom({
    Expression<int>? userId,
    Expression<String>? parentUId,
    Expression<String>? name,
    Expression<int>? order,
    Expression<int>? id,
    Expression<String>? uid,
    Expression<DateTime>? createDateTime,
    Expression<bool>? isDeleted,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (parentUId != null) 'parent_u_id': parentUId,
      if (name != null) 'name': name,
      if (order != null) 'order': order,
      if (id != null) 'id': id,
      if (uid != null) 'uid': uid,
      if (createDateTime != null) 'create_date_time': createDateTime,
      if (isDeleted != null) 'is_deleted': isDeleted,
    });
  }

  DataInspectionClassificationEntityCompanion copyWith({
    Value<int>? userId,
    Value<String?>? parentUId,
    Value<String>? name,
    Value<int>? order,
    Value<int>? id,
    Value<String>? uid,
    Value<DateTime>? createDateTime,
    Value<bool>? isDeleted,
  }) {
    return DataInspectionClassificationEntityCompanion(
      userId: userId ?? this.userId,
      parentUId: parentUId ?? this.parentUId,
      name: name ?? this.name,
      order: order ?? this.order,
      id: id ?? this.id,
      uid: uid ?? this.uid,
      createDateTime: createDateTime ?? this.createDateTime,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (parentUId.present) {
      map['parent_u_id'] = Variable<String>(parentUId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (order.present) {
      map['order'] = Variable<int>(order.value);
    }
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (createDateTime.present) {
      map['create_date_time'] = Variable<DateTime>(createDateTime.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DataInspectionClassificationEntityCompanion(')
          ..write('userId: $userId, ')
          ..write('parentUId: $parentUId, ')
          ..write('name: $name, ')
          ..write('order: $order, ')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }
}

class $DataInspectionRecordEntityTable extends DataInspectionRecordEntity
    with
        TableInfo<
          $DataInspectionRecordEntityTable,
          DataInspectionRecordEntity
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DataInspectionRecordEntityTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createDateTimeMeta = const VerificationMeta(
    'createDateTime',
  );
  @override
  late final GeneratedColumn<DateTime> createDateTime =
      GeneratedColumn<DateTime>(
        'create_date_time',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
        defaultValue: currentDateAndTime,
      );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _dataInsepectionClassificationUidMeta =
      const VerificationMeta('dataInsepectionClassificationUid');
  @override
  late final GeneratedColumn<String> dataInsepectionClassificationUid =
      GeneratedColumn<String>(
        'data_insepection_classification_uid',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _photoMeta = const VerificationMeta('photo');
  @override
  late final GeneratedColumn<Uint8List> photo = GeneratedColumn<Uint8List>(
    'photo',
    aliasedName,
    true,
    type: DriftSqlType.blob,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _inspectionTimeMeta = const VerificationMeta(
    'inspectionTime',
  );
  @override
  late final GeneratedColumn<DateTime> inspectionTime =
      GeneratedColumn<DateTime>(
        'inspection_time',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _locationMeta = const VerificationMeta(
    'location',
  );
  @override
  late final GeneratedColumn<String> location = GeneratedColumn<String>(
    'location',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _inspecetionPersonMeta = const VerificationMeta(
    'inspecetionPerson',
  );
  @override
  late final GeneratedColumn<String> inspecetionPerson =
      GeneratedColumn<String>(
        'inspecetion_person',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _inspecetionNameMeta = const VerificationMeta(
    'inspecetionName',
  );
  @override
  late final GeneratedColumn<String> inspecetionName = GeneratedColumn<String>(
    'inspecetion_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _inspecetionMarkMeta = const VerificationMeta(
    'inspecetionMark',
  );
  @override
  late final GeneratedColumn<String> inspecetionMark = GeneratedColumn<String>(
    'inspecetion_mark',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    uid,
    createDateTime,
    isDeleted,
    dataInsepectionClassificationUid,
    photo,
    inspectionTime,
    location,
    inspecetionPerson,
    inspecetionName,
    inspecetionMark,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'data_inspection_record_entity';
  @override
  VerificationContext validateIntegrity(
    Insertable<DataInspectionRecordEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    if (data.containsKey('create_date_time')) {
      context.handle(
        _createDateTimeMeta,
        createDateTime.isAcceptableOrUnknown(
          data['create_date_time']!,
          _createDateTimeMeta,
        ),
      );
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    if (data.containsKey('data_insepection_classification_uid')) {
      context.handle(
        _dataInsepectionClassificationUidMeta,
        dataInsepectionClassificationUid.isAcceptableOrUnknown(
          data['data_insepection_classification_uid']!,
          _dataInsepectionClassificationUidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_dataInsepectionClassificationUidMeta);
    }
    if (data.containsKey('photo')) {
      context.handle(
        _photoMeta,
        photo.isAcceptableOrUnknown(data['photo']!, _photoMeta),
      );
    }
    if (data.containsKey('inspection_time')) {
      context.handle(
        _inspectionTimeMeta,
        inspectionTime.isAcceptableOrUnknown(
          data['inspection_time']!,
          _inspectionTimeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_inspectionTimeMeta);
    }
    if (data.containsKey('location')) {
      context.handle(
        _locationMeta,
        location.isAcceptableOrUnknown(data['location']!, _locationMeta),
      );
    }
    if (data.containsKey('inspecetion_person')) {
      context.handle(
        _inspecetionPersonMeta,
        inspecetionPerson.isAcceptableOrUnknown(
          data['inspecetion_person']!,
          _inspecetionPersonMeta,
        ),
      );
    }
    if (data.containsKey('inspecetion_name')) {
      context.handle(
        _inspecetionNameMeta,
        inspecetionName.isAcceptableOrUnknown(
          data['inspecetion_name']!,
          _inspecetionNameMeta,
        ),
      );
    }
    if (data.containsKey('inspecetion_mark')) {
      context.handle(
        _inspecetionMarkMeta,
        inspecetionMark.isAcceptableOrUnknown(
          data['inspecetion_mark']!,
          _inspecetionMarkMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DataInspectionRecordEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DataInspectionRecordEntity(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      createDateTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}create_date_time'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
      dataInsepectionClassificationUid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}data_insepection_classification_uid'],
      )!,
      photo: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}photo'],
      ),
      inspectionTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}inspection_time'],
      )!,
      location: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location'],
      ),
      inspecetionPerson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}inspecetion_person'],
      ),
      inspecetionName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}inspecetion_name'],
      ),
      inspecetionMark: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}inspecetion_mark'],
      ),
    );
  }

  @override
  $DataInspectionRecordEntityTable createAlias(String alias) {
    return $DataInspectionRecordEntityTable(attachedDatabase, alias);
  }
}

class DataInspectionRecordEntity extends DataClass
    implements Insertable<DataInspectionRecordEntity> {
  final int id;
  final String uid;
  final DateTime createDateTime;
  final bool isDeleted;
  final String dataInsepectionClassificationUid;
  final Uint8List? photo;
  final DateTime inspectionTime;
  final String? location;
  final String? inspecetionPerson;
  final String? inspecetionName;
  final String? inspecetionMark;
  const DataInspectionRecordEntity({
    required this.id,
    required this.uid,
    required this.createDateTime,
    required this.isDeleted,
    required this.dataInsepectionClassificationUid,
    this.photo,
    required this.inspectionTime,
    this.location,
    this.inspecetionPerson,
    this.inspecetionName,
    this.inspecetionMark,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['uid'] = Variable<String>(uid);
    map['create_date_time'] = Variable<DateTime>(createDateTime);
    map['is_deleted'] = Variable<bool>(isDeleted);
    map['data_insepection_classification_uid'] = Variable<String>(
      dataInsepectionClassificationUid,
    );
    if (!nullToAbsent || photo != null) {
      map['photo'] = Variable<Uint8List>(photo);
    }
    map['inspection_time'] = Variable<DateTime>(inspectionTime);
    if (!nullToAbsent || location != null) {
      map['location'] = Variable<String>(location);
    }
    if (!nullToAbsent || inspecetionPerson != null) {
      map['inspecetion_person'] = Variable<String>(inspecetionPerson);
    }
    if (!nullToAbsent || inspecetionName != null) {
      map['inspecetion_name'] = Variable<String>(inspecetionName);
    }
    if (!nullToAbsent || inspecetionMark != null) {
      map['inspecetion_mark'] = Variable<String>(inspecetionMark);
    }
    return map;
  }

  DataInspectionRecordEntityCompanion toCompanion(bool nullToAbsent) {
    return DataInspectionRecordEntityCompanion(
      id: Value(id),
      uid: Value(uid),
      createDateTime: Value(createDateTime),
      isDeleted: Value(isDeleted),
      dataInsepectionClassificationUid: Value(dataInsepectionClassificationUid),
      photo: photo == null && nullToAbsent
          ? const Value.absent()
          : Value(photo),
      inspectionTime: Value(inspectionTime),
      location: location == null && nullToAbsent
          ? const Value.absent()
          : Value(location),
      inspecetionPerson: inspecetionPerson == null && nullToAbsent
          ? const Value.absent()
          : Value(inspecetionPerson),
      inspecetionName: inspecetionName == null && nullToAbsent
          ? const Value.absent()
          : Value(inspecetionName),
      inspecetionMark: inspecetionMark == null && nullToAbsent
          ? const Value.absent()
          : Value(inspecetionMark),
    );
  }

  factory DataInspectionRecordEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DataInspectionRecordEntity(
      id: serializer.fromJson<int>(json['id']),
      uid: serializer.fromJson<String>(json['uid']),
      createDateTime: serializer.fromJson<DateTime>(json['createDateTime']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
      dataInsepectionClassificationUid: serializer.fromJson<String>(
        json['dataInsepectionClassificationUid'],
      ),
      photo: serializer.fromJson<Uint8List?>(json['photo']),
      inspectionTime: serializer.fromJson<DateTime>(json['inspectionTime']),
      location: serializer.fromJson<String?>(json['location']),
      inspecetionPerson: serializer.fromJson<String?>(
        json['inspecetionPerson'],
      ),
      inspecetionName: serializer.fromJson<String?>(json['inspecetionName']),
      inspecetionMark: serializer.fromJson<String?>(json['inspecetionMark']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'uid': serializer.toJson<String>(uid),
      'createDateTime': serializer.toJson<DateTime>(createDateTime),
      'isDeleted': serializer.toJson<bool>(isDeleted),
      'dataInsepectionClassificationUid': serializer.toJson<String>(
        dataInsepectionClassificationUid,
      ),
      'photo': serializer.toJson<Uint8List?>(photo),
      'inspectionTime': serializer.toJson<DateTime>(inspectionTime),
      'location': serializer.toJson<String?>(location),
      'inspecetionPerson': serializer.toJson<String?>(inspecetionPerson),
      'inspecetionName': serializer.toJson<String?>(inspecetionName),
      'inspecetionMark': serializer.toJson<String?>(inspecetionMark),
    };
  }

  DataInspectionRecordEntity copyWith({
    int? id,
    String? uid,
    DateTime? createDateTime,
    bool? isDeleted,
    String? dataInsepectionClassificationUid,
    Value<Uint8List?> photo = const Value.absent(),
    DateTime? inspectionTime,
    Value<String?> location = const Value.absent(),
    Value<String?> inspecetionPerson = const Value.absent(),
    Value<String?> inspecetionName = const Value.absent(),
    Value<String?> inspecetionMark = const Value.absent(),
  }) => DataInspectionRecordEntity(
    id: id ?? this.id,
    uid: uid ?? this.uid,
    createDateTime: createDateTime ?? this.createDateTime,
    isDeleted: isDeleted ?? this.isDeleted,
    dataInsepectionClassificationUid:
        dataInsepectionClassificationUid ??
        this.dataInsepectionClassificationUid,
    photo: photo.present ? photo.value : this.photo,
    inspectionTime: inspectionTime ?? this.inspectionTime,
    location: location.present ? location.value : this.location,
    inspecetionPerson: inspecetionPerson.present
        ? inspecetionPerson.value
        : this.inspecetionPerson,
    inspecetionName: inspecetionName.present
        ? inspecetionName.value
        : this.inspecetionName,
    inspecetionMark: inspecetionMark.present
        ? inspecetionMark.value
        : this.inspecetionMark,
  );
  DataInspectionRecordEntity copyWithCompanion(
    DataInspectionRecordEntityCompanion data,
  ) {
    return DataInspectionRecordEntity(
      id: data.id.present ? data.id.value : this.id,
      uid: data.uid.present ? data.uid.value : this.uid,
      createDateTime: data.createDateTime.present
          ? data.createDateTime.value
          : this.createDateTime,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
      dataInsepectionClassificationUid:
          data.dataInsepectionClassificationUid.present
          ? data.dataInsepectionClassificationUid.value
          : this.dataInsepectionClassificationUid,
      photo: data.photo.present ? data.photo.value : this.photo,
      inspectionTime: data.inspectionTime.present
          ? data.inspectionTime.value
          : this.inspectionTime,
      location: data.location.present ? data.location.value : this.location,
      inspecetionPerson: data.inspecetionPerson.present
          ? data.inspecetionPerson.value
          : this.inspecetionPerson,
      inspecetionName: data.inspecetionName.present
          ? data.inspecetionName.value
          : this.inspecetionName,
      inspecetionMark: data.inspecetionMark.present
          ? data.inspecetionMark.value
          : this.inspecetionMark,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DataInspectionRecordEntity(')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write(
            'dataInsepectionClassificationUid: $dataInsepectionClassificationUid, ',
          )
          ..write('photo: $photo, ')
          ..write('inspectionTime: $inspectionTime, ')
          ..write('location: $location, ')
          ..write('inspecetionPerson: $inspecetionPerson, ')
          ..write('inspecetionName: $inspecetionName, ')
          ..write('inspecetionMark: $inspecetionMark')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    uid,
    createDateTime,
    isDeleted,
    dataInsepectionClassificationUid,
    $driftBlobEquality.hash(photo),
    inspectionTime,
    location,
    inspecetionPerson,
    inspecetionName,
    inspecetionMark,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DataInspectionRecordEntity &&
          other.id == this.id &&
          other.uid == this.uid &&
          other.createDateTime == this.createDateTime &&
          other.isDeleted == this.isDeleted &&
          other.dataInsepectionClassificationUid ==
              this.dataInsepectionClassificationUid &&
          $driftBlobEquality.equals(other.photo, this.photo) &&
          other.inspectionTime == this.inspectionTime &&
          other.location == this.location &&
          other.inspecetionPerson == this.inspecetionPerson &&
          other.inspecetionName == this.inspecetionName &&
          other.inspecetionMark == this.inspecetionMark);
}

class DataInspectionRecordEntityCompanion
    extends UpdateCompanion<DataInspectionRecordEntity> {
  final Value<int> id;
  final Value<String> uid;
  final Value<DateTime> createDateTime;
  final Value<bool> isDeleted;
  final Value<String> dataInsepectionClassificationUid;
  final Value<Uint8List?> photo;
  final Value<DateTime> inspectionTime;
  final Value<String?> location;
  final Value<String?> inspecetionPerson;
  final Value<String?> inspecetionName;
  final Value<String?> inspecetionMark;
  const DataInspectionRecordEntityCompanion({
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.dataInsepectionClassificationUid = const Value.absent(),
    this.photo = const Value.absent(),
    this.inspectionTime = const Value.absent(),
    this.location = const Value.absent(),
    this.inspecetionPerson = const Value.absent(),
    this.inspecetionName = const Value.absent(),
    this.inspecetionMark = const Value.absent(),
  });
  DataInspectionRecordEntityCompanion.insert({
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    required String dataInsepectionClassificationUid,
    this.photo = const Value.absent(),
    required DateTime inspectionTime,
    this.location = const Value.absent(),
    this.inspecetionPerson = const Value.absent(),
    this.inspecetionName = const Value.absent(),
    this.inspecetionMark = const Value.absent(),
  }) : dataInsepectionClassificationUid = Value(
         dataInsepectionClassificationUid,
       ),
       inspectionTime = Value(inspectionTime);
  static Insertable<DataInspectionRecordEntity> custom({
    Expression<int>? id,
    Expression<String>? uid,
    Expression<DateTime>? createDateTime,
    Expression<bool>? isDeleted,
    Expression<String>? dataInsepectionClassificationUid,
    Expression<Uint8List>? photo,
    Expression<DateTime>? inspectionTime,
    Expression<String>? location,
    Expression<String>? inspecetionPerson,
    Expression<String>? inspecetionName,
    Expression<String>? inspecetionMark,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (uid != null) 'uid': uid,
      if (createDateTime != null) 'create_date_time': createDateTime,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (dataInsepectionClassificationUid != null)
        'data_insepection_classification_uid': dataInsepectionClassificationUid,
      if (photo != null) 'photo': photo,
      if (inspectionTime != null) 'inspection_time': inspectionTime,
      if (location != null) 'location': location,
      if (inspecetionPerson != null) 'inspecetion_person': inspecetionPerson,
      if (inspecetionName != null) 'inspecetion_name': inspecetionName,
      if (inspecetionMark != null) 'inspecetion_mark': inspecetionMark,
    });
  }

  DataInspectionRecordEntityCompanion copyWith({
    Value<int>? id,
    Value<String>? uid,
    Value<DateTime>? createDateTime,
    Value<bool>? isDeleted,
    Value<String>? dataInsepectionClassificationUid,
    Value<Uint8List?>? photo,
    Value<DateTime>? inspectionTime,
    Value<String?>? location,
    Value<String?>? inspecetionPerson,
    Value<String?>? inspecetionName,
    Value<String?>? inspecetionMark,
  }) {
    return DataInspectionRecordEntityCompanion(
      id: id ?? this.id,
      uid: uid ?? this.uid,
      createDateTime: createDateTime ?? this.createDateTime,
      isDeleted: isDeleted ?? this.isDeleted,
      dataInsepectionClassificationUid:
          dataInsepectionClassificationUid ??
          this.dataInsepectionClassificationUid,
      photo: photo ?? this.photo,
      inspectionTime: inspectionTime ?? this.inspectionTime,
      location: location ?? this.location,
      inspecetionPerson: inspecetionPerson ?? this.inspecetionPerson,
      inspecetionName: inspecetionName ?? this.inspecetionName,
      inspecetionMark: inspecetionMark ?? this.inspecetionMark,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (createDateTime.present) {
      map['create_date_time'] = Variable<DateTime>(createDateTime.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (dataInsepectionClassificationUid.present) {
      map['data_insepection_classification_uid'] = Variable<String>(
        dataInsepectionClassificationUid.value,
      );
    }
    if (photo.present) {
      map['photo'] = Variable<Uint8List>(photo.value);
    }
    if (inspectionTime.present) {
      map['inspection_time'] = Variable<DateTime>(inspectionTime.value);
    }
    if (location.present) {
      map['location'] = Variable<String>(location.value);
    }
    if (inspecetionPerson.present) {
      map['inspecetion_person'] = Variable<String>(inspecetionPerson.value);
    }
    if (inspecetionName.present) {
      map['inspecetion_name'] = Variable<String>(inspecetionName.value);
    }
    if (inspecetionMark.present) {
      map['inspecetion_mark'] = Variable<String>(inspecetionMark.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DataInspectionRecordEntityCompanion(')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write(
            'dataInsepectionClassificationUid: $dataInsepectionClassificationUid, ',
          )
          ..write('photo: $photo, ')
          ..write('inspectionTime: $inspectionTime, ')
          ..write('location: $location, ')
          ..write('inspecetionPerson: $inspecetionPerson, ')
          ..write('inspecetionName: $inspecetionName, ')
          ..write('inspecetionMark: $inspecetionMark')
          ..write(')'))
        .toString();
  }
}

class $DataInspectionPointEntityTable extends DataInspectionPointEntity
    with TableInfo<$DataInspectionPointEntityTable, DataInspectionPointEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DataInspectionPointEntityTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createDateTimeMeta = const VerificationMeta(
    'createDateTime',
  );
  @override
  late final GeneratedColumn<DateTime> createDateTime =
      GeneratedColumn<DateTime>(
        'create_date_time',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
        defaultValue: currentDateAndTime,
      );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _dataInspectionRecordUIdMeta =
      const VerificationMeta('dataInspectionRecordUId');
  @override
  late final GeneratedColumn<String> dataInspectionRecordUId =
      GeneratedColumn<String>(
        'data_inspection_record_u_id',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _pointNameMeta = const VerificationMeta(
    'pointName',
  );
  @override
  late final GeneratedColumn<String> pointName = GeneratedColumn<String>(
    'point_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pointMarkMeta = const VerificationMeta(
    'pointMark',
  );
  @override
  late final GeneratedColumn<String> pointMark = GeneratedColumn<String>(
    'point_mark',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pointOrderMeta = const VerificationMeta(
    'pointOrder',
  );
  @override
  late final GeneratedColumn<int> pointOrder = GeneratedColumn<int>(
    'point_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    uid,
    createDateTime,
    isDeleted,
    dataInspectionRecordUId,
    pointName,
    pointMark,
    pointOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'data_inspection_point_entity';
  @override
  VerificationContext validateIntegrity(
    Insertable<DataInspectionPointEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    if (data.containsKey('create_date_time')) {
      context.handle(
        _createDateTimeMeta,
        createDateTime.isAcceptableOrUnknown(
          data['create_date_time']!,
          _createDateTimeMeta,
        ),
      );
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    if (data.containsKey('data_inspection_record_u_id')) {
      context.handle(
        _dataInspectionRecordUIdMeta,
        dataInspectionRecordUId.isAcceptableOrUnknown(
          data['data_inspection_record_u_id']!,
          _dataInspectionRecordUIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_dataInspectionRecordUIdMeta);
    }
    if (data.containsKey('point_name')) {
      context.handle(
        _pointNameMeta,
        pointName.isAcceptableOrUnknown(data['point_name']!, _pointNameMeta),
      );
    } else if (isInserting) {
      context.missing(_pointNameMeta);
    }
    if (data.containsKey('point_mark')) {
      context.handle(
        _pointMarkMeta,
        pointMark.isAcceptableOrUnknown(data['point_mark']!, _pointMarkMeta),
      );
    }
    if (data.containsKey('point_order')) {
      context.handle(
        _pointOrderMeta,
        pointOrder.isAcceptableOrUnknown(data['point_order']!, _pointOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DataInspectionPointEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DataInspectionPointEntity(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      createDateTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}create_date_time'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
      dataInspectionRecordUId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}data_inspection_record_u_id'],
      )!,
      pointName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}point_name'],
      )!,
      pointMark: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}point_mark'],
      ),
      pointOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}point_order'],
      )!,
    );
  }

  @override
  $DataInspectionPointEntityTable createAlias(String alias) {
    return $DataInspectionPointEntityTable(attachedDatabase, alias);
  }
}

class DataInspectionPointEntity extends DataClass
    implements Insertable<DataInspectionPointEntity> {
  final int id;
  final String uid;
  final DateTime createDateTime;
  final bool isDeleted;
  final String dataInspectionRecordUId;
  final String pointName;
  final String? pointMark;
  final int pointOrder;
  const DataInspectionPointEntity({
    required this.id,
    required this.uid,
    required this.createDateTime,
    required this.isDeleted,
    required this.dataInspectionRecordUId,
    required this.pointName,
    this.pointMark,
    required this.pointOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['uid'] = Variable<String>(uid);
    map['create_date_time'] = Variable<DateTime>(createDateTime);
    map['is_deleted'] = Variable<bool>(isDeleted);
    map['data_inspection_record_u_id'] = Variable<String>(
      dataInspectionRecordUId,
    );
    map['point_name'] = Variable<String>(pointName);
    if (!nullToAbsent || pointMark != null) {
      map['point_mark'] = Variable<String>(pointMark);
    }
    map['point_order'] = Variable<int>(pointOrder);
    return map;
  }

  DataInspectionPointEntityCompanion toCompanion(bool nullToAbsent) {
    return DataInspectionPointEntityCompanion(
      id: Value(id),
      uid: Value(uid),
      createDateTime: Value(createDateTime),
      isDeleted: Value(isDeleted),
      dataInspectionRecordUId: Value(dataInspectionRecordUId),
      pointName: Value(pointName),
      pointMark: pointMark == null && nullToAbsent
          ? const Value.absent()
          : Value(pointMark),
      pointOrder: Value(pointOrder),
    );
  }

  factory DataInspectionPointEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DataInspectionPointEntity(
      id: serializer.fromJson<int>(json['id']),
      uid: serializer.fromJson<String>(json['uid']),
      createDateTime: serializer.fromJson<DateTime>(json['createDateTime']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
      dataInspectionRecordUId: serializer.fromJson<String>(
        json['dataInspectionRecordUId'],
      ),
      pointName: serializer.fromJson<String>(json['pointName']),
      pointMark: serializer.fromJson<String?>(json['pointMark']),
      pointOrder: serializer.fromJson<int>(json['pointOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'uid': serializer.toJson<String>(uid),
      'createDateTime': serializer.toJson<DateTime>(createDateTime),
      'isDeleted': serializer.toJson<bool>(isDeleted),
      'dataInspectionRecordUId': serializer.toJson<String>(
        dataInspectionRecordUId,
      ),
      'pointName': serializer.toJson<String>(pointName),
      'pointMark': serializer.toJson<String?>(pointMark),
      'pointOrder': serializer.toJson<int>(pointOrder),
    };
  }

  DataInspectionPointEntity copyWith({
    int? id,
    String? uid,
    DateTime? createDateTime,
    bool? isDeleted,
    String? dataInspectionRecordUId,
    String? pointName,
    Value<String?> pointMark = const Value.absent(),
    int? pointOrder,
  }) => DataInspectionPointEntity(
    id: id ?? this.id,
    uid: uid ?? this.uid,
    createDateTime: createDateTime ?? this.createDateTime,
    isDeleted: isDeleted ?? this.isDeleted,
    dataInspectionRecordUId:
        dataInspectionRecordUId ?? this.dataInspectionRecordUId,
    pointName: pointName ?? this.pointName,
    pointMark: pointMark.present ? pointMark.value : this.pointMark,
    pointOrder: pointOrder ?? this.pointOrder,
  );
  DataInspectionPointEntity copyWithCompanion(
    DataInspectionPointEntityCompanion data,
  ) {
    return DataInspectionPointEntity(
      id: data.id.present ? data.id.value : this.id,
      uid: data.uid.present ? data.uid.value : this.uid,
      createDateTime: data.createDateTime.present
          ? data.createDateTime.value
          : this.createDateTime,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
      dataInspectionRecordUId: data.dataInspectionRecordUId.present
          ? data.dataInspectionRecordUId.value
          : this.dataInspectionRecordUId,
      pointName: data.pointName.present ? data.pointName.value : this.pointName,
      pointMark: data.pointMark.present ? data.pointMark.value : this.pointMark,
      pointOrder: data.pointOrder.present
          ? data.pointOrder.value
          : this.pointOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DataInspectionPointEntity(')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('dataInspectionRecordUId: $dataInspectionRecordUId, ')
          ..write('pointName: $pointName, ')
          ..write('pointMark: $pointMark, ')
          ..write('pointOrder: $pointOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    uid,
    createDateTime,
    isDeleted,
    dataInspectionRecordUId,
    pointName,
    pointMark,
    pointOrder,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DataInspectionPointEntity &&
          other.id == this.id &&
          other.uid == this.uid &&
          other.createDateTime == this.createDateTime &&
          other.isDeleted == this.isDeleted &&
          other.dataInspectionRecordUId == this.dataInspectionRecordUId &&
          other.pointName == this.pointName &&
          other.pointMark == this.pointMark &&
          other.pointOrder == this.pointOrder);
}

class DataInspectionPointEntityCompanion
    extends UpdateCompanion<DataInspectionPointEntity> {
  final Value<int> id;
  final Value<String> uid;
  final Value<DateTime> createDateTime;
  final Value<bool> isDeleted;
  final Value<String> dataInspectionRecordUId;
  final Value<String> pointName;
  final Value<String?> pointMark;
  final Value<int> pointOrder;
  const DataInspectionPointEntityCompanion({
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.dataInspectionRecordUId = const Value.absent(),
    this.pointName = const Value.absent(),
    this.pointMark = const Value.absent(),
    this.pointOrder = const Value.absent(),
  });
  DataInspectionPointEntityCompanion.insert({
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    required String dataInspectionRecordUId,
    required String pointName,
    this.pointMark = const Value.absent(),
    this.pointOrder = const Value.absent(),
  }) : dataInspectionRecordUId = Value(dataInspectionRecordUId),
       pointName = Value(pointName);
  static Insertable<DataInspectionPointEntity> custom({
    Expression<int>? id,
    Expression<String>? uid,
    Expression<DateTime>? createDateTime,
    Expression<bool>? isDeleted,
    Expression<String>? dataInspectionRecordUId,
    Expression<String>? pointName,
    Expression<String>? pointMark,
    Expression<int>? pointOrder,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (uid != null) 'uid': uid,
      if (createDateTime != null) 'create_date_time': createDateTime,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (dataInspectionRecordUId != null)
        'data_inspection_record_u_id': dataInspectionRecordUId,
      if (pointName != null) 'point_name': pointName,
      if (pointMark != null) 'point_mark': pointMark,
      if (pointOrder != null) 'point_order': pointOrder,
    });
  }

  DataInspectionPointEntityCompanion copyWith({
    Value<int>? id,
    Value<String>? uid,
    Value<DateTime>? createDateTime,
    Value<bool>? isDeleted,
    Value<String>? dataInspectionRecordUId,
    Value<String>? pointName,
    Value<String?>? pointMark,
    Value<int>? pointOrder,
  }) {
    return DataInspectionPointEntityCompanion(
      id: id ?? this.id,
      uid: uid ?? this.uid,
      createDateTime: createDateTime ?? this.createDateTime,
      isDeleted: isDeleted ?? this.isDeleted,
      dataInspectionRecordUId:
          dataInspectionRecordUId ?? this.dataInspectionRecordUId,
      pointName: pointName ?? this.pointName,
      pointMark: pointMark ?? this.pointMark,
      pointOrder: pointOrder ?? this.pointOrder,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (createDateTime.present) {
      map['create_date_time'] = Variable<DateTime>(createDateTime.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (dataInspectionRecordUId.present) {
      map['data_inspection_record_u_id'] = Variable<String>(
        dataInspectionRecordUId.value,
      );
    }
    if (pointName.present) {
      map['point_name'] = Variable<String>(pointName.value);
    }
    if (pointMark.present) {
      map['point_mark'] = Variable<String>(pointMark.value);
    }
    if (pointOrder.present) {
      map['point_order'] = Variable<int>(pointOrder.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DataInspectionPointEntityCompanion(')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('dataInspectionRecordUId: $dataInspectionRecordUId, ')
          ..write('pointName: $pointName, ')
          ..write('pointMark: $pointMark, ')
          ..write('pointOrder: $pointOrder')
          ..write(')'))
        .toString();
  }
}

class $DataInspectionPacketEntityTable extends DataInspectionPacketEntity
    with
        TableInfo<
          $DataInspectionPacketEntityTable,
          DataInspectionPacketEntity
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DataInspectionPacketEntityTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _mtCodeMeta = const VerificationMeta('mtCode');
  @override
  late final GeneratedColumn<int> mtCode = GeneratedColumn<int>(
    'mt_code',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mtNameMeta = const VerificationMeta('mtName');
  @override
  late final GeneratedColumn<String> mtName = GeneratedColumn<String>(
    'mt_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uniteCodeMeta = const VerificationMeta(
    'uniteCode',
  );
  @override
  late final GeneratedColumn<int> uniteCode = GeneratedColumn<int>(
    'unite_code',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uniteNameMeta = const VerificationMeta(
    'uniteName',
  );
  @override
  late final GeneratedColumn<String> uniteName = GeneratedColumn<String>(
    'unite_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _decimalPlacesMeta = const VerificationMeta(
    'decimalPlaces',
  );
  @override
  late final GeneratedColumn<int> decimalPlaces = GeneratedColumn<int>(
    'decimal_places',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<double> value = GeneratedColumn<double>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createDateTimeMeta = const VerificationMeta(
    'createDateTime',
  );
  @override
  late final GeneratedColumn<DateTime> createDateTime =
      GeneratedColumn<DateTime>(
        'create_date_time',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
        defaultValue: currentDateAndTime,
      );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _dataInspectionRecordUIdMeta =
      const VerificationMeta('dataInspectionRecordUId');
  @override
  late final GeneratedColumn<String> dataInspectionRecordUId =
      GeneratedColumn<String>(
        'data_inspection_record_u_id',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  @override
  List<GeneratedColumn> get $columns => [
    mtCode,
    mtName,
    uniteCode,
    uniteName,
    decimalPlaces,
    value,
    id,
    uid,
    createDateTime,
    isDeleted,
    dataInspectionRecordUId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'data_inspection_packet_entity';
  @override
  VerificationContext validateIntegrity(
    Insertable<DataInspectionPacketEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('mt_code')) {
      context.handle(
        _mtCodeMeta,
        mtCode.isAcceptableOrUnknown(data['mt_code']!, _mtCodeMeta),
      );
    } else if (isInserting) {
      context.missing(_mtCodeMeta);
    }
    if (data.containsKey('mt_name')) {
      context.handle(
        _mtNameMeta,
        mtName.isAcceptableOrUnknown(data['mt_name']!, _mtNameMeta),
      );
    } else if (isInserting) {
      context.missing(_mtNameMeta);
    }
    if (data.containsKey('unite_code')) {
      context.handle(
        _uniteCodeMeta,
        uniteCode.isAcceptableOrUnknown(data['unite_code']!, _uniteCodeMeta),
      );
    } else if (isInserting) {
      context.missing(_uniteCodeMeta);
    }
    if (data.containsKey('unite_name')) {
      context.handle(
        _uniteNameMeta,
        uniteName.isAcceptableOrUnknown(data['unite_name']!, _uniteNameMeta),
      );
    } else if (isInserting) {
      context.missing(_uniteNameMeta);
    }
    if (data.containsKey('decimal_places')) {
      context.handle(
        _decimalPlacesMeta,
        decimalPlaces.isAcceptableOrUnknown(
          data['decimal_places']!,
          _decimalPlacesMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_decimalPlacesMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    if (data.containsKey('create_date_time')) {
      context.handle(
        _createDateTimeMeta,
        createDateTime.isAcceptableOrUnknown(
          data['create_date_time']!,
          _createDateTimeMeta,
        ),
      );
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    if (data.containsKey('data_inspection_record_u_id')) {
      context.handle(
        _dataInspectionRecordUIdMeta,
        dataInspectionRecordUId.isAcceptableOrUnknown(
          data['data_inspection_record_u_id']!,
          _dataInspectionRecordUIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_dataInspectionRecordUIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DataInspectionPacketEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DataInspectionPacketEntity(
      mtCode: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}mt_code'],
      )!,
      mtName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mt_name'],
      )!,
      uniteCode: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unite_code'],
      )!,
      uniteName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unite_name'],
      )!,
      decimalPlaces: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}decimal_places'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}value'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      createDateTime: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}create_date_time'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
      dataInspectionRecordUId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}data_inspection_record_u_id'],
      )!,
    );
  }

  @override
  $DataInspectionPacketEntityTable createAlias(String alias) {
    return $DataInspectionPacketEntityTable(attachedDatabase, alias);
  }
}

class DataInspectionPacketEntity extends DataClass
    implements Insertable<DataInspectionPacketEntity> {
  final int mtCode;
  final String mtName;
  final int uniteCode;
  final String uniteName;
  final int decimalPlaces;
  final double value;
  final int id;
  final String uid;
  final DateTime createDateTime;
  final bool isDeleted;
  final String dataInspectionRecordUId;
  const DataInspectionPacketEntity({
    required this.mtCode,
    required this.mtName,
    required this.uniteCode,
    required this.uniteName,
    required this.decimalPlaces,
    required this.value,
    required this.id,
    required this.uid,
    required this.createDateTime,
    required this.isDeleted,
    required this.dataInspectionRecordUId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['mt_code'] = Variable<int>(mtCode);
    map['mt_name'] = Variable<String>(mtName);
    map['unite_code'] = Variable<int>(uniteCode);
    map['unite_name'] = Variable<String>(uniteName);
    map['decimal_places'] = Variable<int>(decimalPlaces);
    map['value'] = Variable<double>(value);
    map['id'] = Variable<int>(id);
    map['uid'] = Variable<String>(uid);
    map['create_date_time'] = Variable<DateTime>(createDateTime);
    map['is_deleted'] = Variable<bool>(isDeleted);
    map['data_inspection_record_u_id'] = Variable<String>(
      dataInspectionRecordUId,
    );
    return map;
  }

  DataInspectionPacketEntityCompanion toCompanion(bool nullToAbsent) {
    return DataInspectionPacketEntityCompanion(
      mtCode: Value(mtCode),
      mtName: Value(mtName),
      uniteCode: Value(uniteCode),
      uniteName: Value(uniteName),
      decimalPlaces: Value(decimalPlaces),
      value: Value(value),
      id: Value(id),
      uid: Value(uid),
      createDateTime: Value(createDateTime),
      isDeleted: Value(isDeleted),
      dataInspectionRecordUId: Value(dataInspectionRecordUId),
    );
  }

  factory DataInspectionPacketEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DataInspectionPacketEntity(
      mtCode: serializer.fromJson<int>(json['mtCode']),
      mtName: serializer.fromJson<String>(json['mtName']),
      uniteCode: serializer.fromJson<int>(json['uniteCode']),
      uniteName: serializer.fromJson<String>(json['uniteName']),
      decimalPlaces: serializer.fromJson<int>(json['decimalPlaces']),
      value: serializer.fromJson<double>(json['value']),
      id: serializer.fromJson<int>(json['id']),
      uid: serializer.fromJson<String>(json['uid']),
      createDateTime: serializer.fromJson<DateTime>(json['createDateTime']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
      dataInspectionRecordUId: serializer.fromJson<String>(
        json['dataInspectionRecordUId'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'mtCode': serializer.toJson<int>(mtCode),
      'mtName': serializer.toJson<String>(mtName),
      'uniteCode': serializer.toJson<int>(uniteCode),
      'uniteName': serializer.toJson<String>(uniteName),
      'decimalPlaces': serializer.toJson<int>(decimalPlaces),
      'value': serializer.toJson<double>(value),
      'id': serializer.toJson<int>(id),
      'uid': serializer.toJson<String>(uid),
      'createDateTime': serializer.toJson<DateTime>(createDateTime),
      'isDeleted': serializer.toJson<bool>(isDeleted),
      'dataInspectionRecordUId': serializer.toJson<String>(
        dataInspectionRecordUId,
      ),
    };
  }

  DataInspectionPacketEntity copyWith({
    int? mtCode,
    String? mtName,
    int? uniteCode,
    String? uniteName,
    int? decimalPlaces,
    double? value,
    int? id,
    String? uid,
    DateTime? createDateTime,
    bool? isDeleted,
    String? dataInspectionRecordUId,
  }) => DataInspectionPacketEntity(
    mtCode: mtCode ?? this.mtCode,
    mtName: mtName ?? this.mtName,
    uniteCode: uniteCode ?? this.uniteCode,
    uniteName: uniteName ?? this.uniteName,
    decimalPlaces: decimalPlaces ?? this.decimalPlaces,
    value: value ?? this.value,
    id: id ?? this.id,
    uid: uid ?? this.uid,
    createDateTime: createDateTime ?? this.createDateTime,
    isDeleted: isDeleted ?? this.isDeleted,
    dataInspectionRecordUId:
        dataInspectionRecordUId ?? this.dataInspectionRecordUId,
  );
  DataInspectionPacketEntity copyWithCompanion(
    DataInspectionPacketEntityCompanion data,
  ) {
    return DataInspectionPacketEntity(
      mtCode: data.mtCode.present ? data.mtCode.value : this.mtCode,
      mtName: data.mtName.present ? data.mtName.value : this.mtName,
      uniteCode: data.uniteCode.present ? data.uniteCode.value : this.uniteCode,
      uniteName: data.uniteName.present ? data.uniteName.value : this.uniteName,
      decimalPlaces: data.decimalPlaces.present
          ? data.decimalPlaces.value
          : this.decimalPlaces,
      value: data.value.present ? data.value.value : this.value,
      id: data.id.present ? data.id.value : this.id,
      uid: data.uid.present ? data.uid.value : this.uid,
      createDateTime: data.createDateTime.present
          ? data.createDateTime.value
          : this.createDateTime,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
      dataInspectionRecordUId: data.dataInspectionRecordUId.present
          ? data.dataInspectionRecordUId.value
          : this.dataInspectionRecordUId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DataInspectionPacketEntity(')
          ..write('mtCode: $mtCode, ')
          ..write('mtName: $mtName, ')
          ..write('uniteCode: $uniteCode, ')
          ..write('uniteName: $uniteName, ')
          ..write('decimalPlaces: $decimalPlaces, ')
          ..write('value: $value, ')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('dataInspectionRecordUId: $dataInspectionRecordUId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    mtCode,
    mtName,
    uniteCode,
    uniteName,
    decimalPlaces,
    value,
    id,
    uid,
    createDateTime,
    isDeleted,
    dataInspectionRecordUId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DataInspectionPacketEntity &&
          other.mtCode == this.mtCode &&
          other.mtName == this.mtName &&
          other.uniteCode == this.uniteCode &&
          other.uniteName == this.uniteName &&
          other.decimalPlaces == this.decimalPlaces &&
          other.value == this.value &&
          other.id == this.id &&
          other.uid == this.uid &&
          other.createDateTime == this.createDateTime &&
          other.isDeleted == this.isDeleted &&
          other.dataInspectionRecordUId == this.dataInspectionRecordUId);
}

class DataInspectionPacketEntityCompanion
    extends UpdateCompanion<DataInspectionPacketEntity> {
  final Value<int> mtCode;
  final Value<String> mtName;
  final Value<int> uniteCode;
  final Value<String> uniteName;
  final Value<int> decimalPlaces;
  final Value<double> value;
  final Value<int> id;
  final Value<String> uid;
  final Value<DateTime> createDateTime;
  final Value<bool> isDeleted;
  final Value<String> dataInspectionRecordUId;
  const DataInspectionPacketEntityCompanion({
    this.mtCode = const Value.absent(),
    this.mtName = const Value.absent(),
    this.uniteCode = const Value.absent(),
    this.uniteName = const Value.absent(),
    this.decimalPlaces = const Value.absent(),
    this.value = const Value.absent(),
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.dataInspectionRecordUId = const Value.absent(),
  });
  DataInspectionPacketEntityCompanion.insert({
    required int mtCode,
    required String mtName,
    required int uniteCode,
    required String uniteName,
    required int decimalPlaces,
    required double value,
    this.id = const Value.absent(),
    this.uid = const Value.absent(),
    this.createDateTime = const Value.absent(),
    this.isDeleted = const Value.absent(),
    required String dataInspectionRecordUId,
  }) : mtCode = Value(mtCode),
       mtName = Value(mtName),
       uniteCode = Value(uniteCode),
       uniteName = Value(uniteName),
       decimalPlaces = Value(decimalPlaces),
       value = Value(value),
       dataInspectionRecordUId = Value(dataInspectionRecordUId);
  static Insertable<DataInspectionPacketEntity> custom({
    Expression<int>? mtCode,
    Expression<String>? mtName,
    Expression<int>? uniteCode,
    Expression<String>? uniteName,
    Expression<int>? decimalPlaces,
    Expression<double>? value,
    Expression<int>? id,
    Expression<String>? uid,
    Expression<DateTime>? createDateTime,
    Expression<bool>? isDeleted,
    Expression<String>? dataInspectionRecordUId,
  }) {
    return RawValuesInsertable({
      if (mtCode != null) 'mt_code': mtCode,
      if (mtName != null) 'mt_name': mtName,
      if (uniteCode != null) 'unite_code': uniteCode,
      if (uniteName != null) 'unite_name': uniteName,
      if (decimalPlaces != null) 'decimal_places': decimalPlaces,
      if (value != null) 'value': value,
      if (id != null) 'id': id,
      if (uid != null) 'uid': uid,
      if (createDateTime != null) 'create_date_time': createDateTime,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (dataInspectionRecordUId != null)
        'data_inspection_record_u_id': dataInspectionRecordUId,
    });
  }

  DataInspectionPacketEntityCompanion copyWith({
    Value<int>? mtCode,
    Value<String>? mtName,
    Value<int>? uniteCode,
    Value<String>? uniteName,
    Value<int>? decimalPlaces,
    Value<double>? value,
    Value<int>? id,
    Value<String>? uid,
    Value<DateTime>? createDateTime,
    Value<bool>? isDeleted,
    Value<String>? dataInspectionRecordUId,
  }) {
    return DataInspectionPacketEntityCompanion(
      mtCode: mtCode ?? this.mtCode,
      mtName: mtName ?? this.mtName,
      uniteCode: uniteCode ?? this.uniteCode,
      uniteName: uniteName ?? this.uniteName,
      decimalPlaces: decimalPlaces ?? this.decimalPlaces,
      value: value ?? this.value,
      id: id ?? this.id,
      uid: uid ?? this.uid,
      createDateTime: createDateTime ?? this.createDateTime,
      isDeleted: isDeleted ?? this.isDeleted,
      dataInspectionRecordUId:
          dataInspectionRecordUId ?? this.dataInspectionRecordUId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (mtCode.present) {
      map['mt_code'] = Variable<int>(mtCode.value);
    }
    if (mtName.present) {
      map['mt_name'] = Variable<String>(mtName.value);
    }
    if (uniteCode.present) {
      map['unite_code'] = Variable<int>(uniteCode.value);
    }
    if (uniteName.present) {
      map['unite_name'] = Variable<String>(uniteName.value);
    }
    if (decimalPlaces.present) {
      map['decimal_places'] = Variable<int>(decimalPlaces.value);
    }
    if (value.present) {
      map['value'] = Variable<double>(value.value);
    }
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (createDateTime.present) {
      map['create_date_time'] = Variable<DateTime>(createDateTime.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (dataInspectionRecordUId.present) {
      map['data_inspection_record_u_id'] = Variable<String>(
        dataInspectionRecordUId.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DataInspectionPacketEntityCompanion(')
          ..write('mtCode: $mtCode, ')
          ..write('mtName: $mtName, ')
          ..write('uniteCode: $uniteCode, ')
          ..write('uniteName: $uniteName, ')
          ..write('decimalPlaces: $decimalPlaces, ')
          ..write('value: $value, ')
          ..write('id: $id, ')
          ..write('uid: $uid, ')
          ..write('createDateTime: $createDateTime, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('dataInspectionRecordUId: $dataInspectionRecordUId')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $DataCollectionClassificationEntityTable
  dataCollectionClassificationEntity = $DataCollectionClassificationEntityTable(
    this,
  );
  late final $DataCollectionRecordEntityTable dataCollectionRecordEntity =
      $DataCollectionRecordEntityTable(this);
  late final $DataCollectionPacketEntityTable dataCollectionPacketEntity =
      $DataCollectionPacketEntityTable(this);
  late final $DataInspectionClassificationEntityTable
  dataInspectionClassificationEntity = $DataInspectionClassificationEntityTable(
    this,
  );
  late final $DataInspectionRecordEntityTable dataInspectionRecordEntity =
      $DataInspectionRecordEntityTable(this);
  late final $DataInspectionPointEntityTable dataInspectionPointEntity =
      $DataInspectionPointEntityTable(this);
  late final $DataInspectionPacketEntityTable dataInspectionPacketEntity =
      $DataInspectionPacketEntityTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    dataCollectionClassificationEntity,
    dataCollectionRecordEntity,
    dataCollectionPacketEntity,
    dataInspectionClassificationEntity,
    dataInspectionRecordEntity,
    dataInspectionPointEntity,
    dataInspectionPacketEntity,
  ];
}

typedef $$DataCollectionClassificationEntityTableCreateCompanionBuilder =
    DataCollectionClassificationEntityCompanion Function({
      required int userId,
      Value<String?> parentUId,
      required String name,
      Value<int> order,
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
    });
typedef $$DataCollectionClassificationEntityTableUpdateCompanionBuilder =
    DataCollectionClassificationEntityCompanion Function({
      Value<int> userId,
      Value<String?> parentUId,
      Value<String> name,
      Value<int> order,
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
    });

class $$DataCollectionClassificationEntityTableFilterComposer
    extends Composer<_$AppDatabase, $DataCollectionClassificationEntityTable> {
  $$DataCollectionClassificationEntityTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentUId => $composableBuilder(
    column: $table.parentUId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get order => $composableBuilder(
    column: $table.order,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DataCollectionClassificationEntityTableOrderingComposer
    extends Composer<_$AppDatabase, $DataCollectionClassificationEntityTable> {
  $$DataCollectionClassificationEntityTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentUId => $composableBuilder(
    column: $table.parentUId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get order => $composableBuilder(
    column: $table.order,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DataCollectionClassificationEntityTableAnnotationComposer
    extends Composer<_$AppDatabase, $DataCollectionClassificationEntityTable> {
  $$DataCollectionClassificationEntityTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get parentUId =>
      $composableBuilder(column: $table.parentUId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get order =>
      $composableBuilder(column: $table.order, builder: (column) => column);

  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$DataCollectionClassificationEntityTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DataCollectionClassificationEntityTable,
          DataCollectionClassificationEntity,
          $$DataCollectionClassificationEntityTableFilterComposer,
          $$DataCollectionClassificationEntityTableOrderingComposer,
          $$DataCollectionClassificationEntityTableAnnotationComposer,
          $$DataCollectionClassificationEntityTableCreateCompanionBuilder,
          $$DataCollectionClassificationEntityTableUpdateCompanionBuilder,
          (
            DataCollectionClassificationEntity,
            BaseReferences<
              _$AppDatabase,
              $DataCollectionClassificationEntityTable,
              DataCollectionClassificationEntity
            >,
          ),
          DataCollectionClassificationEntity,
          PrefetchHooks Function()
        > {
  $$DataCollectionClassificationEntityTableTableManager(
    _$AppDatabase db,
    $DataCollectionClassificationEntityTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DataCollectionClassificationEntityTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$DataCollectionClassificationEntityTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$DataCollectionClassificationEntityTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> userId = const Value.absent(),
                Value<String?> parentUId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> order = const Value.absent(),
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
              }) => DataCollectionClassificationEntityCompanion(
                userId: userId,
                parentUId: parentUId,
                name: name,
                order: order,
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
              ),
          createCompanionCallback:
              ({
                required int userId,
                Value<String?> parentUId = const Value.absent(),
                required String name,
                Value<int> order = const Value.absent(),
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
              }) => DataCollectionClassificationEntityCompanion.insert(
                userId: userId,
                parentUId: parentUId,
                name: name,
                order: order,
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DataCollectionClassificationEntityTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DataCollectionClassificationEntityTable,
      DataCollectionClassificationEntity,
      $$DataCollectionClassificationEntityTableFilterComposer,
      $$DataCollectionClassificationEntityTableOrderingComposer,
      $$DataCollectionClassificationEntityTableAnnotationComposer,
      $$DataCollectionClassificationEntityTableCreateCompanionBuilder,
      $$DataCollectionClassificationEntityTableUpdateCompanionBuilder,
      (
        DataCollectionClassificationEntity,
        BaseReferences<
          _$AppDatabase,
          $DataCollectionClassificationEntityTable,
          DataCollectionClassificationEntity
        >,
      ),
      DataCollectionClassificationEntity,
      PrefetchHooks Function()
    >;
typedef $$DataCollectionRecordEntityTableCreateCompanionBuilder =
    DataCollectionRecordEntityCompanion Function({
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      required String dataCollectionClassificationUId,
    });
typedef $$DataCollectionRecordEntityTableUpdateCompanionBuilder =
    DataCollectionRecordEntityCompanion Function({
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      Value<String> dataCollectionClassificationUId,
    });

class $$DataCollectionRecordEntityTableFilterComposer
    extends Composer<_$AppDatabase, $DataCollectionRecordEntityTable> {
  $$DataCollectionRecordEntityTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dataCollectionClassificationUId =>
      $composableBuilder(
        column: $table.dataCollectionClassificationUId,
        builder: (column) => ColumnFilters(column),
      );
}

class $$DataCollectionRecordEntityTableOrderingComposer
    extends Composer<_$AppDatabase, $DataCollectionRecordEntityTable> {
  $$DataCollectionRecordEntityTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataCollectionClassificationUId =>
      $composableBuilder(
        column: $table.dataCollectionClassificationUId,
        builder: (column) => ColumnOrderings(column),
      );
}

class $$DataCollectionRecordEntityTableAnnotationComposer
    extends Composer<_$AppDatabase, $DataCollectionRecordEntityTable> {
  $$DataCollectionRecordEntityTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);

  GeneratedColumn<String> get dataCollectionClassificationUId =>
      $composableBuilder(
        column: $table.dataCollectionClassificationUId,
        builder: (column) => column,
      );
}

class $$DataCollectionRecordEntityTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DataCollectionRecordEntityTable,
          DataCollectionRecordEntity,
          $$DataCollectionRecordEntityTableFilterComposer,
          $$DataCollectionRecordEntityTableOrderingComposer,
          $$DataCollectionRecordEntityTableAnnotationComposer,
          $$DataCollectionRecordEntityTableCreateCompanionBuilder,
          $$DataCollectionRecordEntityTableUpdateCompanionBuilder,
          (
            DataCollectionRecordEntity,
            BaseReferences<
              _$AppDatabase,
              $DataCollectionRecordEntityTable,
              DataCollectionRecordEntity
            >,
          ),
          DataCollectionRecordEntity,
          PrefetchHooks Function()
        > {
  $$DataCollectionRecordEntityTableTableManager(
    _$AppDatabase db,
    $DataCollectionRecordEntityTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DataCollectionRecordEntityTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$DataCollectionRecordEntityTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$DataCollectionRecordEntityTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<String> dataCollectionClassificationUId =
                    const Value.absent(),
              }) => DataCollectionRecordEntityCompanion(
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataCollectionClassificationUId:
                    dataCollectionClassificationUId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                required String dataCollectionClassificationUId,
              }) => DataCollectionRecordEntityCompanion.insert(
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataCollectionClassificationUId:
                    dataCollectionClassificationUId,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DataCollectionRecordEntityTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DataCollectionRecordEntityTable,
      DataCollectionRecordEntity,
      $$DataCollectionRecordEntityTableFilterComposer,
      $$DataCollectionRecordEntityTableOrderingComposer,
      $$DataCollectionRecordEntityTableAnnotationComposer,
      $$DataCollectionRecordEntityTableCreateCompanionBuilder,
      $$DataCollectionRecordEntityTableUpdateCompanionBuilder,
      (
        DataCollectionRecordEntity,
        BaseReferences<
          _$AppDatabase,
          $DataCollectionRecordEntityTable,
          DataCollectionRecordEntity
        >,
      ),
      DataCollectionRecordEntity,
      PrefetchHooks Function()
    >;
typedef $$DataCollectionPacketEntityTableCreateCompanionBuilder =
    DataCollectionPacketEntityCompanion Function({
      required int mtCode,
      required String mtName,
      required int uniteCode,
      required String uniteName,
      required int decimalPlaces,
      required double value,
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      required String dataCollectionRecordUId,
    });
typedef $$DataCollectionPacketEntityTableUpdateCompanionBuilder =
    DataCollectionPacketEntityCompanion Function({
      Value<int> mtCode,
      Value<String> mtName,
      Value<int> uniteCode,
      Value<String> uniteName,
      Value<int> decimalPlaces,
      Value<double> value,
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      Value<String> dataCollectionRecordUId,
    });

class $$DataCollectionPacketEntityTableFilterComposer
    extends Composer<_$AppDatabase, $DataCollectionPacketEntityTable> {
  $$DataCollectionPacketEntityTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get mtCode => $composableBuilder(
    column: $table.mtCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mtName => $composableBuilder(
    column: $table.mtName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get uniteCode => $composableBuilder(
    column: $table.uniteCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uniteName => $composableBuilder(
    column: $table.uniteName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dataCollectionRecordUId => $composableBuilder(
    column: $table.dataCollectionRecordUId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DataCollectionPacketEntityTableOrderingComposer
    extends Composer<_$AppDatabase, $DataCollectionPacketEntityTable> {
  $$DataCollectionPacketEntityTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get mtCode => $composableBuilder(
    column: $table.mtCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mtName => $composableBuilder(
    column: $table.mtName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get uniteCode => $composableBuilder(
    column: $table.uniteCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uniteName => $composableBuilder(
    column: $table.uniteName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataCollectionRecordUId => $composableBuilder(
    column: $table.dataCollectionRecordUId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DataCollectionPacketEntityTableAnnotationComposer
    extends Composer<_$AppDatabase, $DataCollectionPacketEntityTable> {
  $$DataCollectionPacketEntityTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get mtCode =>
      $composableBuilder(column: $table.mtCode, builder: (column) => column);

  GeneratedColumn<String> get mtName =>
      $composableBuilder(column: $table.mtName, builder: (column) => column);

  GeneratedColumn<int> get uniteCode =>
      $composableBuilder(column: $table.uniteCode, builder: (column) => column);

  GeneratedColumn<String> get uniteName =>
      $composableBuilder(column: $table.uniteName, builder: (column) => column);

  GeneratedColumn<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => column,
  );

  GeneratedColumn<double> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);

  GeneratedColumn<String> get dataCollectionRecordUId => $composableBuilder(
    column: $table.dataCollectionRecordUId,
    builder: (column) => column,
  );
}

class $$DataCollectionPacketEntityTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DataCollectionPacketEntityTable,
          DataCollectionPacketEntity,
          $$DataCollectionPacketEntityTableFilterComposer,
          $$DataCollectionPacketEntityTableOrderingComposer,
          $$DataCollectionPacketEntityTableAnnotationComposer,
          $$DataCollectionPacketEntityTableCreateCompanionBuilder,
          $$DataCollectionPacketEntityTableUpdateCompanionBuilder,
          (
            DataCollectionPacketEntity,
            BaseReferences<
              _$AppDatabase,
              $DataCollectionPacketEntityTable,
              DataCollectionPacketEntity
            >,
          ),
          DataCollectionPacketEntity,
          PrefetchHooks Function()
        > {
  $$DataCollectionPacketEntityTableTableManager(
    _$AppDatabase db,
    $DataCollectionPacketEntityTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DataCollectionPacketEntityTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$DataCollectionPacketEntityTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$DataCollectionPacketEntityTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> mtCode = const Value.absent(),
                Value<String> mtName = const Value.absent(),
                Value<int> uniteCode = const Value.absent(),
                Value<String> uniteName = const Value.absent(),
                Value<int> decimalPlaces = const Value.absent(),
                Value<double> value = const Value.absent(),
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<String> dataCollectionRecordUId = const Value.absent(),
              }) => DataCollectionPacketEntityCompanion(
                mtCode: mtCode,
                mtName: mtName,
                uniteCode: uniteCode,
                uniteName: uniteName,
                decimalPlaces: decimalPlaces,
                value: value,
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataCollectionRecordUId: dataCollectionRecordUId,
              ),
          createCompanionCallback:
              ({
                required int mtCode,
                required String mtName,
                required int uniteCode,
                required String uniteName,
                required int decimalPlaces,
                required double value,
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                required String dataCollectionRecordUId,
              }) => DataCollectionPacketEntityCompanion.insert(
                mtCode: mtCode,
                mtName: mtName,
                uniteCode: uniteCode,
                uniteName: uniteName,
                decimalPlaces: decimalPlaces,
                value: value,
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataCollectionRecordUId: dataCollectionRecordUId,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DataCollectionPacketEntityTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DataCollectionPacketEntityTable,
      DataCollectionPacketEntity,
      $$DataCollectionPacketEntityTableFilterComposer,
      $$DataCollectionPacketEntityTableOrderingComposer,
      $$DataCollectionPacketEntityTableAnnotationComposer,
      $$DataCollectionPacketEntityTableCreateCompanionBuilder,
      $$DataCollectionPacketEntityTableUpdateCompanionBuilder,
      (
        DataCollectionPacketEntity,
        BaseReferences<
          _$AppDatabase,
          $DataCollectionPacketEntityTable,
          DataCollectionPacketEntity
        >,
      ),
      DataCollectionPacketEntity,
      PrefetchHooks Function()
    >;
typedef $$DataInspectionClassificationEntityTableCreateCompanionBuilder =
    DataInspectionClassificationEntityCompanion Function({
      required int userId,
      Value<String?> parentUId,
      required String name,
      Value<int> order,
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
    });
typedef $$DataInspectionClassificationEntityTableUpdateCompanionBuilder =
    DataInspectionClassificationEntityCompanion Function({
      Value<int> userId,
      Value<String?> parentUId,
      Value<String> name,
      Value<int> order,
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
    });

class $$DataInspectionClassificationEntityTableFilterComposer
    extends Composer<_$AppDatabase, $DataInspectionClassificationEntityTable> {
  $$DataInspectionClassificationEntityTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentUId => $composableBuilder(
    column: $table.parentUId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get order => $composableBuilder(
    column: $table.order,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DataInspectionClassificationEntityTableOrderingComposer
    extends Composer<_$AppDatabase, $DataInspectionClassificationEntityTable> {
  $$DataInspectionClassificationEntityTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentUId => $composableBuilder(
    column: $table.parentUId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get order => $composableBuilder(
    column: $table.order,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DataInspectionClassificationEntityTableAnnotationComposer
    extends Composer<_$AppDatabase, $DataInspectionClassificationEntityTable> {
  $$DataInspectionClassificationEntityTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get parentUId =>
      $composableBuilder(column: $table.parentUId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get order =>
      $composableBuilder(column: $table.order, builder: (column) => column);

  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$DataInspectionClassificationEntityTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DataInspectionClassificationEntityTable,
          DataInspectionClassificationEntity,
          $$DataInspectionClassificationEntityTableFilterComposer,
          $$DataInspectionClassificationEntityTableOrderingComposer,
          $$DataInspectionClassificationEntityTableAnnotationComposer,
          $$DataInspectionClassificationEntityTableCreateCompanionBuilder,
          $$DataInspectionClassificationEntityTableUpdateCompanionBuilder,
          (
            DataInspectionClassificationEntity,
            BaseReferences<
              _$AppDatabase,
              $DataInspectionClassificationEntityTable,
              DataInspectionClassificationEntity
            >,
          ),
          DataInspectionClassificationEntity,
          PrefetchHooks Function()
        > {
  $$DataInspectionClassificationEntityTableTableManager(
    _$AppDatabase db,
    $DataInspectionClassificationEntityTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DataInspectionClassificationEntityTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$DataInspectionClassificationEntityTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$DataInspectionClassificationEntityTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> userId = const Value.absent(),
                Value<String?> parentUId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> order = const Value.absent(),
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
              }) => DataInspectionClassificationEntityCompanion(
                userId: userId,
                parentUId: parentUId,
                name: name,
                order: order,
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
              ),
          createCompanionCallback:
              ({
                required int userId,
                Value<String?> parentUId = const Value.absent(),
                required String name,
                Value<int> order = const Value.absent(),
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
              }) => DataInspectionClassificationEntityCompanion.insert(
                userId: userId,
                parentUId: parentUId,
                name: name,
                order: order,
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DataInspectionClassificationEntityTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DataInspectionClassificationEntityTable,
      DataInspectionClassificationEntity,
      $$DataInspectionClassificationEntityTableFilterComposer,
      $$DataInspectionClassificationEntityTableOrderingComposer,
      $$DataInspectionClassificationEntityTableAnnotationComposer,
      $$DataInspectionClassificationEntityTableCreateCompanionBuilder,
      $$DataInspectionClassificationEntityTableUpdateCompanionBuilder,
      (
        DataInspectionClassificationEntity,
        BaseReferences<
          _$AppDatabase,
          $DataInspectionClassificationEntityTable,
          DataInspectionClassificationEntity
        >,
      ),
      DataInspectionClassificationEntity,
      PrefetchHooks Function()
    >;
typedef $$DataInspectionRecordEntityTableCreateCompanionBuilder =
    DataInspectionRecordEntityCompanion Function({
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      required String dataInsepectionClassificationUid,
      Value<Uint8List?> photo,
      required DateTime inspectionTime,
      Value<String?> location,
      Value<String?> inspecetionPerson,
      Value<String?> inspecetionName,
      Value<String?> inspecetionMark,
    });
typedef $$DataInspectionRecordEntityTableUpdateCompanionBuilder =
    DataInspectionRecordEntityCompanion Function({
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      Value<String> dataInsepectionClassificationUid,
      Value<Uint8List?> photo,
      Value<DateTime> inspectionTime,
      Value<String?> location,
      Value<String?> inspecetionPerson,
      Value<String?> inspecetionName,
      Value<String?> inspecetionMark,
    });

class $$DataInspectionRecordEntityTableFilterComposer
    extends Composer<_$AppDatabase, $DataInspectionRecordEntityTable> {
  $$DataInspectionRecordEntityTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dataInsepectionClassificationUid =>
      $composableBuilder(
        column: $table.dataInsepectionClassificationUid,
        builder: (column) => ColumnFilters(column),
      );

  ColumnFilters<Uint8List> get photo => $composableBuilder(
    column: $table.photo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get inspectionTime => $composableBuilder(
    column: $table.inspectionTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get inspecetionPerson => $composableBuilder(
    column: $table.inspecetionPerson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get inspecetionName => $composableBuilder(
    column: $table.inspecetionName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get inspecetionMark => $composableBuilder(
    column: $table.inspecetionMark,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DataInspectionRecordEntityTableOrderingComposer
    extends Composer<_$AppDatabase, $DataInspectionRecordEntityTable> {
  $$DataInspectionRecordEntityTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataInsepectionClassificationUid =>
      $composableBuilder(
        column: $table.dataInsepectionClassificationUid,
        builder: (column) => ColumnOrderings(column),
      );

  ColumnOrderings<Uint8List> get photo => $composableBuilder(
    column: $table.photo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get inspectionTime => $composableBuilder(
    column: $table.inspectionTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get inspecetionPerson => $composableBuilder(
    column: $table.inspecetionPerson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get inspecetionName => $composableBuilder(
    column: $table.inspecetionName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get inspecetionMark => $composableBuilder(
    column: $table.inspecetionMark,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DataInspectionRecordEntityTableAnnotationComposer
    extends Composer<_$AppDatabase, $DataInspectionRecordEntityTable> {
  $$DataInspectionRecordEntityTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);

  GeneratedColumn<String> get dataInsepectionClassificationUid =>
      $composableBuilder(
        column: $table.dataInsepectionClassificationUid,
        builder: (column) => column,
      );

  GeneratedColumn<Uint8List> get photo =>
      $composableBuilder(column: $table.photo, builder: (column) => column);

  GeneratedColumn<DateTime> get inspectionTime => $composableBuilder(
    column: $table.inspectionTime,
    builder: (column) => column,
  );

  GeneratedColumn<String> get location =>
      $composableBuilder(column: $table.location, builder: (column) => column);

  GeneratedColumn<String> get inspecetionPerson => $composableBuilder(
    column: $table.inspecetionPerson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get inspecetionName => $composableBuilder(
    column: $table.inspecetionName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get inspecetionMark => $composableBuilder(
    column: $table.inspecetionMark,
    builder: (column) => column,
  );
}

class $$DataInspectionRecordEntityTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DataInspectionRecordEntityTable,
          DataInspectionRecordEntity,
          $$DataInspectionRecordEntityTableFilterComposer,
          $$DataInspectionRecordEntityTableOrderingComposer,
          $$DataInspectionRecordEntityTableAnnotationComposer,
          $$DataInspectionRecordEntityTableCreateCompanionBuilder,
          $$DataInspectionRecordEntityTableUpdateCompanionBuilder,
          (
            DataInspectionRecordEntity,
            BaseReferences<
              _$AppDatabase,
              $DataInspectionRecordEntityTable,
              DataInspectionRecordEntity
            >,
          ),
          DataInspectionRecordEntity,
          PrefetchHooks Function()
        > {
  $$DataInspectionRecordEntityTableTableManager(
    _$AppDatabase db,
    $DataInspectionRecordEntityTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DataInspectionRecordEntityTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$DataInspectionRecordEntityTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$DataInspectionRecordEntityTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<String> dataInsepectionClassificationUid =
                    const Value.absent(),
                Value<Uint8List?> photo = const Value.absent(),
                Value<DateTime> inspectionTime = const Value.absent(),
                Value<String?> location = const Value.absent(),
                Value<String?> inspecetionPerson = const Value.absent(),
                Value<String?> inspecetionName = const Value.absent(),
                Value<String?> inspecetionMark = const Value.absent(),
              }) => DataInspectionRecordEntityCompanion(
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataInsepectionClassificationUid:
                    dataInsepectionClassificationUid,
                photo: photo,
                inspectionTime: inspectionTime,
                location: location,
                inspecetionPerson: inspecetionPerson,
                inspecetionName: inspecetionName,
                inspecetionMark: inspecetionMark,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                required String dataInsepectionClassificationUid,
                Value<Uint8List?> photo = const Value.absent(),
                required DateTime inspectionTime,
                Value<String?> location = const Value.absent(),
                Value<String?> inspecetionPerson = const Value.absent(),
                Value<String?> inspecetionName = const Value.absent(),
                Value<String?> inspecetionMark = const Value.absent(),
              }) => DataInspectionRecordEntityCompanion.insert(
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataInsepectionClassificationUid:
                    dataInsepectionClassificationUid,
                photo: photo,
                inspectionTime: inspectionTime,
                location: location,
                inspecetionPerson: inspecetionPerson,
                inspecetionName: inspecetionName,
                inspecetionMark: inspecetionMark,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DataInspectionRecordEntityTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DataInspectionRecordEntityTable,
      DataInspectionRecordEntity,
      $$DataInspectionRecordEntityTableFilterComposer,
      $$DataInspectionRecordEntityTableOrderingComposer,
      $$DataInspectionRecordEntityTableAnnotationComposer,
      $$DataInspectionRecordEntityTableCreateCompanionBuilder,
      $$DataInspectionRecordEntityTableUpdateCompanionBuilder,
      (
        DataInspectionRecordEntity,
        BaseReferences<
          _$AppDatabase,
          $DataInspectionRecordEntityTable,
          DataInspectionRecordEntity
        >,
      ),
      DataInspectionRecordEntity,
      PrefetchHooks Function()
    >;
typedef $$DataInspectionPointEntityTableCreateCompanionBuilder =
    DataInspectionPointEntityCompanion Function({
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      required String dataInspectionRecordUId,
      required String pointName,
      Value<String?> pointMark,
      Value<int> pointOrder,
    });
typedef $$DataInspectionPointEntityTableUpdateCompanionBuilder =
    DataInspectionPointEntityCompanion Function({
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      Value<String> dataInspectionRecordUId,
      Value<String> pointName,
      Value<String?> pointMark,
      Value<int> pointOrder,
    });

class $$DataInspectionPointEntityTableFilterComposer
    extends Composer<_$AppDatabase, $DataInspectionPointEntityTable> {
  $$DataInspectionPointEntityTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dataInspectionRecordUId => $composableBuilder(
    column: $table.dataInspectionRecordUId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pointName => $composableBuilder(
    column: $table.pointName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pointMark => $composableBuilder(
    column: $table.pointMark,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pointOrder => $composableBuilder(
    column: $table.pointOrder,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DataInspectionPointEntityTableOrderingComposer
    extends Composer<_$AppDatabase, $DataInspectionPointEntityTable> {
  $$DataInspectionPointEntityTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataInspectionRecordUId => $composableBuilder(
    column: $table.dataInspectionRecordUId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pointName => $composableBuilder(
    column: $table.pointName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pointMark => $composableBuilder(
    column: $table.pointMark,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pointOrder => $composableBuilder(
    column: $table.pointOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DataInspectionPointEntityTableAnnotationComposer
    extends Composer<_$AppDatabase, $DataInspectionPointEntityTable> {
  $$DataInspectionPointEntityTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);

  GeneratedColumn<String> get dataInspectionRecordUId => $composableBuilder(
    column: $table.dataInspectionRecordUId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pointName =>
      $composableBuilder(column: $table.pointName, builder: (column) => column);

  GeneratedColumn<String> get pointMark =>
      $composableBuilder(column: $table.pointMark, builder: (column) => column);

  GeneratedColumn<int> get pointOrder => $composableBuilder(
    column: $table.pointOrder,
    builder: (column) => column,
  );
}

class $$DataInspectionPointEntityTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DataInspectionPointEntityTable,
          DataInspectionPointEntity,
          $$DataInspectionPointEntityTableFilterComposer,
          $$DataInspectionPointEntityTableOrderingComposer,
          $$DataInspectionPointEntityTableAnnotationComposer,
          $$DataInspectionPointEntityTableCreateCompanionBuilder,
          $$DataInspectionPointEntityTableUpdateCompanionBuilder,
          (
            DataInspectionPointEntity,
            BaseReferences<
              _$AppDatabase,
              $DataInspectionPointEntityTable,
              DataInspectionPointEntity
            >,
          ),
          DataInspectionPointEntity,
          PrefetchHooks Function()
        > {
  $$DataInspectionPointEntityTableTableManager(
    _$AppDatabase db,
    $DataInspectionPointEntityTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DataInspectionPointEntityTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$DataInspectionPointEntityTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$DataInspectionPointEntityTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<String> dataInspectionRecordUId = const Value.absent(),
                Value<String> pointName = const Value.absent(),
                Value<String?> pointMark = const Value.absent(),
                Value<int> pointOrder = const Value.absent(),
              }) => DataInspectionPointEntityCompanion(
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataInspectionRecordUId: dataInspectionRecordUId,
                pointName: pointName,
                pointMark: pointMark,
                pointOrder: pointOrder,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                required String dataInspectionRecordUId,
                required String pointName,
                Value<String?> pointMark = const Value.absent(),
                Value<int> pointOrder = const Value.absent(),
              }) => DataInspectionPointEntityCompanion.insert(
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataInspectionRecordUId: dataInspectionRecordUId,
                pointName: pointName,
                pointMark: pointMark,
                pointOrder: pointOrder,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DataInspectionPointEntityTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DataInspectionPointEntityTable,
      DataInspectionPointEntity,
      $$DataInspectionPointEntityTableFilterComposer,
      $$DataInspectionPointEntityTableOrderingComposer,
      $$DataInspectionPointEntityTableAnnotationComposer,
      $$DataInspectionPointEntityTableCreateCompanionBuilder,
      $$DataInspectionPointEntityTableUpdateCompanionBuilder,
      (
        DataInspectionPointEntity,
        BaseReferences<
          _$AppDatabase,
          $DataInspectionPointEntityTable,
          DataInspectionPointEntity
        >,
      ),
      DataInspectionPointEntity,
      PrefetchHooks Function()
    >;
typedef $$DataInspectionPacketEntityTableCreateCompanionBuilder =
    DataInspectionPacketEntityCompanion Function({
      required int mtCode,
      required String mtName,
      required int uniteCode,
      required String uniteName,
      required int decimalPlaces,
      required double value,
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      required String dataInspectionRecordUId,
    });
typedef $$DataInspectionPacketEntityTableUpdateCompanionBuilder =
    DataInspectionPacketEntityCompanion Function({
      Value<int> mtCode,
      Value<String> mtName,
      Value<int> uniteCode,
      Value<String> uniteName,
      Value<int> decimalPlaces,
      Value<double> value,
      Value<int> id,
      Value<String> uid,
      Value<DateTime> createDateTime,
      Value<bool> isDeleted,
      Value<String> dataInspectionRecordUId,
    });

class $$DataInspectionPacketEntityTableFilterComposer
    extends Composer<_$AppDatabase, $DataInspectionPacketEntityTable> {
  $$DataInspectionPacketEntityTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get mtCode => $composableBuilder(
    column: $table.mtCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mtName => $composableBuilder(
    column: $table.mtName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get uniteCode => $composableBuilder(
    column: $table.uniteCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uniteName => $composableBuilder(
    column: $table.uniteName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dataInspectionRecordUId => $composableBuilder(
    column: $table.dataInspectionRecordUId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DataInspectionPacketEntityTableOrderingComposer
    extends Composer<_$AppDatabase, $DataInspectionPacketEntityTable> {
  $$DataInspectionPacketEntityTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get mtCode => $composableBuilder(
    column: $table.mtCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mtName => $composableBuilder(
    column: $table.mtName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get uniteCode => $composableBuilder(
    column: $table.uniteCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uniteName => $composableBuilder(
    column: $table.uniteName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataInspectionRecordUId => $composableBuilder(
    column: $table.dataInspectionRecordUId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DataInspectionPacketEntityTableAnnotationComposer
    extends Composer<_$AppDatabase, $DataInspectionPacketEntityTable> {
  $$DataInspectionPacketEntityTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get mtCode =>
      $composableBuilder(column: $table.mtCode, builder: (column) => column);

  GeneratedColumn<String> get mtName =>
      $composableBuilder(column: $table.mtName, builder: (column) => column);

  GeneratedColumn<int> get uniteCode =>
      $composableBuilder(column: $table.uniteCode, builder: (column) => column);

  GeneratedColumn<String> get uniteName =>
      $composableBuilder(column: $table.uniteName, builder: (column) => column);

  GeneratedColumn<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => column,
  );

  GeneratedColumn<double> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<DateTime> get createDateTime => $composableBuilder(
    column: $table.createDateTime,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);

  GeneratedColumn<String> get dataInspectionRecordUId => $composableBuilder(
    column: $table.dataInspectionRecordUId,
    builder: (column) => column,
  );
}

class $$DataInspectionPacketEntityTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DataInspectionPacketEntityTable,
          DataInspectionPacketEntity,
          $$DataInspectionPacketEntityTableFilterComposer,
          $$DataInspectionPacketEntityTableOrderingComposer,
          $$DataInspectionPacketEntityTableAnnotationComposer,
          $$DataInspectionPacketEntityTableCreateCompanionBuilder,
          $$DataInspectionPacketEntityTableUpdateCompanionBuilder,
          (
            DataInspectionPacketEntity,
            BaseReferences<
              _$AppDatabase,
              $DataInspectionPacketEntityTable,
              DataInspectionPacketEntity
            >,
          ),
          DataInspectionPacketEntity,
          PrefetchHooks Function()
        > {
  $$DataInspectionPacketEntityTableTableManager(
    _$AppDatabase db,
    $DataInspectionPacketEntityTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DataInspectionPacketEntityTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$DataInspectionPacketEntityTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$DataInspectionPacketEntityTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> mtCode = const Value.absent(),
                Value<String> mtName = const Value.absent(),
                Value<int> uniteCode = const Value.absent(),
                Value<String> uniteName = const Value.absent(),
                Value<int> decimalPlaces = const Value.absent(),
                Value<double> value = const Value.absent(),
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<String> dataInspectionRecordUId = const Value.absent(),
              }) => DataInspectionPacketEntityCompanion(
                mtCode: mtCode,
                mtName: mtName,
                uniteCode: uniteCode,
                uniteName: uniteName,
                decimalPlaces: decimalPlaces,
                value: value,
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataInspectionRecordUId: dataInspectionRecordUId,
              ),
          createCompanionCallback:
              ({
                required int mtCode,
                required String mtName,
                required int uniteCode,
                required String uniteName,
                required int decimalPlaces,
                required double value,
                Value<int> id = const Value.absent(),
                Value<String> uid = const Value.absent(),
                Value<DateTime> createDateTime = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                required String dataInspectionRecordUId,
              }) => DataInspectionPacketEntityCompanion.insert(
                mtCode: mtCode,
                mtName: mtName,
                uniteCode: uniteCode,
                uniteName: uniteName,
                decimalPlaces: decimalPlaces,
                value: value,
                id: id,
                uid: uid,
                createDateTime: createDateTime,
                isDeleted: isDeleted,
                dataInspectionRecordUId: dataInspectionRecordUId,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DataInspectionPacketEntityTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DataInspectionPacketEntityTable,
      DataInspectionPacketEntity,
      $$DataInspectionPacketEntityTableFilterComposer,
      $$DataInspectionPacketEntityTableOrderingComposer,
      $$DataInspectionPacketEntityTableAnnotationComposer,
      $$DataInspectionPacketEntityTableCreateCompanionBuilder,
      $$DataInspectionPacketEntityTableUpdateCompanionBuilder,
      (
        DataInspectionPacketEntity,
        BaseReferences<
          _$AppDatabase,
          $DataInspectionPacketEntityTable,
          DataInspectionPacketEntity
        >,
      ),
      DataInspectionPacketEntity,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$DataCollectionClassificationEntityTableTableManager
  get dataCollectionClassificationEntity =>
      $$DataCollectionClassificationEntityTableTableManager(
        _db,
        _db.dataCollectionClassificationEntity,
      );
  $$DataCollectionRecordEntityTableTableManager
  get dataCollectionRecordEntity =>
      $$DataCollectionRecordEntityTableTableManager(
        _db,
        _db.dataCollectionRecordEntity,
      );
  $$DataCollectionPacketEntityTableTableManager
  get dataCollectionPacketEntity =>
      $$DataCollectionPacketEntityTableTableManager(
        _db,
        _db.dataCollectionPacketEntity,
      );
  $$DataInspectionClassificationEntityTableTableManager
  get dataInspectionClassificationEntity =>
      $$DataInspectionClassificationEntityTableTableManager(
        _db,
        _db.dataInspectionClassificationEntity,
      );
  $$DataInspectionRecordEntityTableTableManager
  get dataInspectionRecordEntity =>
      $$DataInspectionRecordEntityTableTableManager(
        _db,
        _db.dataInspectionRecordEntity,
      );
  $$DataInspectionPointEntityTableTableManager get dataInspectionPointEntity =>
      $$DataInspectionPointEntityTableTableManager(
        _db,
        _db.dataInspectionPointEntity,
      );
  $$DataInspectionPacketEntityTableTableManager
  get dataInspectionPacketEntity =>
      $$DataInspectionPacketEntityTableTableManager(
        _db,
        _db.dataInspectionPacketEntity,
      );
}
