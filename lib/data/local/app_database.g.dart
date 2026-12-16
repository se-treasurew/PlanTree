// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $LongTermGoalsTable extends LongTermGoals
    with TableInfo<$LongTermGoalsTable, LongTermGoalRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LongTermGoalsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _colorKeyMeta = const VerificationMeta(
    'colorKey',
  );
  @override
  late final GeneratedColumn<String> colorKey = GeneratedColumn<String>(
    'color_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<double> sortOrder = GeneratedColumn<double>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<int> status = GeneratedColumn<int>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<int> completedAt = GeneratedColumn<int>(
    'completed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  @override
  late final GeneratedColumn<int> archivedAt = GeneratedColumn<int>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    note,
    colorKey,
    sortOrder,
    status,
    createdAt,
    updatedAt,
    completedAt,
    archivedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'long_term_goals';
  @override
  VerificationContext validateIntegrity(
    Insertable<LongTermGoalRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('color_key')) {
      context.handle(
        _colorKeyMeta,
        colorKey.isAcceptableOrUnknown(data['color_key']!, _colorKeyMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LongTermGoalRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LongTermGoalRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      colorKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_key'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}sort_order'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}completed_at'],
      ),
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}archived_at'],
      ),
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
    );
  }

  @override
  $LongTermGoalsTable createAlias(String alias) {
    return $LongTermGoalsTable(attachedDatabase, alias);
  }
}

class LongTermGoalRow extends DataClass implements Insertable<LongTermGoalRow> {
  final String id;
  final String title;
  final String? note;
  final String? colorKey;
  final double sortOrder;
  final int status;
  final int createdAt;
  final int updatedAt;
  final int? completedAt;
  final int? archivedAt;
  final int? deletedAt;
  const LongTermGoalRow({
    required this.id,
    required this.title,
    this.note,
    this.colorKey,
    required this.sortOrder,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.archivedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || colorKey != null) {
      map['color_key'] = Variable<String>(colorKey);
    }
    map['sort_order'] = Variable<double>(sortOrder);
    map['status'] = Variable<int>(status);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<int>(completedAt);
    }
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<int>(archivedAt);
    }
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    return map;
  }

  LongTermGoalsCompanion toCompanion(bool nullToAbsent) {
    return LongTermGoalsCompanion(
      id: Value(id),
      title: Value(title),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      colorKey: colorKey == null && nullToAbsent
          ? const Value.absent()
          : Value(colorKey),
      sortOrder: Value(sortOrder),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory LongTermGoalRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LongTermGoalRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      note: serializer.fromJson<String?>(json['note']),
      colorKey: serializer.fromJson<String?>(json['colorKey']),
      sortOrder: serializer.fromJson<double>(json['sortOrder']),
      status: serializer.fromJson<int>(json['status']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      completedAt: serializer.fromJson<int?>(json['completedAt']),
      archivedAt: serializer.fromJson<int?>(json['archivedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'note': serializer.toJson<String?>(note),
      'colorKey': serializer.toJson<String?>(colorKey),
      'sortOrder': serializer.toJson<double>(sortOrder),
      'status': serializer.toJson<int>(status),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'completedAt': serializer.toJson<int?>(completedAt),
      'archivedAt': serializer.toJson<int?>(archivedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
    };
  }

  LongTermGoalRow copyWith({
    String? id,
    String? title,
    Value<String?> note = const Value.absent(),
    Value<String?> colorKey = const Value.absent(),
    double? sortOrder,
    int? status,
    int? createdAt,
    int? updatedAt,
    Value<int?> completedAt = const Value.absent(),
    Value<int?> archivedAt = const Value.absent(),
    Value<int?> deletedAt = const Value.absent(),
  }) => LongTermGoalRow(
    id: id ?? this.id,
    title: title ?? this.title,
    note: note.present ? note.value : this.note,
    colorKey: colorKey.present ? colorKey.value : this.colorKey,
    sortOrder: sortOrder ?? this.sortOrder,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  LongTermGoalRow copyWithCompanion(LongTermGoalsCompanion data) {
    return LongTermGoalRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      note: data.note.present ? data.note.value : this.note,
      colorKey: data.colorKey.present ? data.colorKey.value : this.colorKey,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LongTermGoalRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('note: $note, ')
          ..write('colorKey: $colorKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    note,
    colorKey,
    sortOrder,
    status,
    createdAt,
    updatedAt,
    completedAt,
    archivedAt,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LongTermGoalRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.note == this.note &&
          other.colorKey == this.colorKey &&
          other.sortOrder == this.sortOrder &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.completedAt == this.completedAt &&
          other.archivedAt == this.archivedAt &&
          other.deletedAt == this.deletedAt);
}

class LongTermGoalsCompanion extends UpdateCompanion<LongTermGoalRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<String?> note;
  final Value<String?> colorKey;
  final Value<double> sortOrder;
  final Value<int> status;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> completedAt;
  final Value<int?> archivedAt;
  final Value<int?> deletedAt;
  final Value<int> rowid;
  const LongTermGoalsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.note = const Value.absent(),
    this.colorKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LongTermGoalsCompanion.insert({
    required String id,
    required String title,
    this.note = const Value.absent(),
    this.colorKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.status = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.completedAt = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LongTermGoalRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? note,
    Expression<String>? colorKey,
    Expression<double>? sortOrder,
    Expression<int>? status,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? completedAt,
    Expression<int>? archivedAt,
    Expression<int>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (note != null) 'note': note,
      if (colorKey != null) 'color_key': colorKey,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (completedAt != null) 'completed_at': completedAt,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LongTermGoalsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String?>? note,
    Value<String?>? colorKey,
    Value<double>? sortOrder,
    Value<int>? status,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? completedAt,
    Value<int?>? archivedAt,
    Value<int?>? deletedAt,
    Value<int>? rowid,
  }) {
    return LongTermGoalsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      note: note ?? this.note,
      colorKey: colorKey ?? this.colorKey,
      sortOrder: sortOrder ?? this.sortOrder,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      archivedAt: archivedAt ?? this.archivedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (colorKey.present) {
      map['color_key'] = Variable<String>(colorKey.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<double>(sortOrder.value);
    }
    if (status.present) {
      map['status'] = Variable<int>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<int>(completedAt.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<int>(archivedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LongTermGoalsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('note: $note, ')
          ..write('colorKey: $colorKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TasksTable extends Tasks with TableInfo<$TasksTable, TaskRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  @override
  late final GeneratedColumn<String> parentId = GeneratedColumn<String>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tasks (id)',
    ),
  );
  static const VerificationMeta _granularityMeta = const VerificationMeta(
    'granularity',
  );
  @override
  late final GeneratedColumn<int> granularity = GeneratedColumn<int>(
    'granularity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _periodKeyMeta = const VerificationMeta(
    'periodKey',
  );
  @override
  late final GeneratedColumn<String> periodKey = GeneratedColumn<String>(
    'period_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalPeriodKeyMeta = const VerificationMeta(
    'originalPeriodKey',
  );
  @override
  late final GeneratedColumn<String> originalPeriodKey =
      GeneratedColumn<String>(
        'original_period_key',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _deferCountMeta = const VerificationMeta(
    'deferCount',
  );
  @override
  late final GeneratedColumn<int> deferCount = GeneratedColumn<int>(
    'defer_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  static const VerificationMeta _startMinuteMeta = const VerificationMeta(
    'startMinute',
  );
  @override
  late final GeneratedColumn<int> startMinute = GeneratedColumn<int>(
    'start_minute',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _endMinuteMeta = const VerificationMeta(
    'endMinute',
  );
  @override
  late final GeneratedColumn<int> endMinute = GeneratedColumn<int>(
    'end_minute',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _remindOffsetMinutesMeta =
      const VerificationMeta('remindOffsetMinutes');
  @override
  late final GeneratedColumn<int> remindOffsetMinutes = GeneratedColumn<int>(
    'remind_offset_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notifiedAtMeta = const VerificationMeta(
    'notifiedAt',
  );
  @override
  late final GeneratedColumn<int> notifiedAt = GeneratedColumn<int>(
    'notified_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<int> status = GeneratedColumn<int>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<double> sortOrder = GeneratedColumn<double>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant<double>(0.0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<int> completedAt = GeneratedColumn<int>(
    'completed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverVersionMeta = const VerificationMeta(
    'serverVersion',
  );
  @override
  late final GeneratedColumn<int> serverVersion = GeneratedColumn<int>(
    'server_version',
    aliasedName,
    false,
    check: () => ComparableExpr(serverVersion).isBiggerOrEqualValue(0),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  static const VerificationMeta _syncDirtyMeta = const VerificationMeta(
    'syncDirty',
  );
  @override
  late final GeneratedColumn<int> syncDirty = GeneratedColumn<int>(
    'sync_dirty',
    aliasedName,
    false,
    check: () => syncDirty.isIn(const <int>[0, 1]),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  static const VerificationMeta _lastModifiedByMeta = const VerificationMeta(
    'lastModifiedBy',
  );
  @override
  late final GeneratedColumn<String> lastModifiedBy = GeneratedColumn<String>(
    'last_modified_by',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _colorKeyMeta = const VerificationMeta(
    'colorKey',
  );
  @override
  late final GeneratedColumn<String> colorKey = GeneratedColumn<String>(
    'color_key',
    aliasedName,
    true,
    check: () => colorKey.isIn(const <String>[
      'red',
      'orange',
      'yellow',
      'green',
      'blue',
      'purple',
    ]),
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _goalIdMeta = const VerificationMeta('goalId');
  @override
  late final GeneratedColumn<String> goalId = GeneratedColumn<String>(
    'goal_id',
    aliasedName,
    true,
    check: () => goalId.isNull() | parentId.isNull(),
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES long_term_goals (id)',
    ),
  );
  static const VerificationMeta _planRevisionIdMeta = const VerificationMeta(
    'planRevisionId',
  );
  @override
  late final GeneratedColumn<String> planRevisionId = GeneratedColumn<String>(
    'plan_revision_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  @override
  late final GeneratedColumn<int> archivedAt = GeneratedColumn<int>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    note,
    parentId,
    granularity,
    periodKey,
    originalPeriodKey,
    deferCount,
    startMinute,
    endMinute,
    remindOffsetMinutes,
    notifiedAt,
    status,
    sortOrder,
    createdAt,
    updatedAt,
    completedAt,
    deletedAt,
    serverVersion,
    syncDirty,
    lastModifiedBy,
    colorKey,
    goalId,
    planRevisionId,
    archivedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<TaskRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('granularity')) {
      context.handle(
        _granularityMeta,
        granularity.isAcceptableOrUnknown(
          data['granularity']!,
          _granularityMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_granularityMeta);
    }
    if (data.containsKey('period_key')) {
      context.handle(
        _periodKeyMeta,
        periodKey.isAcceptableOrUnknown(data['period_key']!, _periodKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_periodKeyMeta);
    }
    if (data.containsKey('original_period_key')) {
      context.handle(
        _originalPeriodKeyMeta,
        originalPeriodKey.isAcceptableOrUnknown(
          data['original_period_key']!,
          _originalPeriodKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_originalPeriodKeyMeta);
    }
    if (data.containsKey('defer_count')) {
      context.handle(
        _deferCountMeta,
        deferCount.isAcceptableOrUnknown(data['defer_count']!, _deferCountMeta),
      );
    }
    if (data.containsKey('start_minute')) {
      context.handle(
        _startMinuteMeta,
        startMinute.isAcceptableOrUnknown(
          data['start_minute']!,
          _startMinuteMeta,
        ),
      );
    }
    if (data.containsKey('end_minute')) {
      context.handle(
        _endMinuteMeta,
        endMinute.isAcceptableOrUnknown(data['end_minute']!, _endMinuteMeta),
      );
    }
    if (data.containsKey('remind_offset_minutes')) {
      context.handle(
        _remindOffsetMinutesMeta,
        remindOffsetMinutes.isAcceptableOrUnknown(
          data['remind_offset_minutes']!,
          _remindOffsetMinutesMeta,
        ),
      );
    }
    if (data.containsKey('notified_at')) {
      context.handle(
        _notifiedAtMeta,
        notifiedAt.isAcceptableOrUnknown(data['notified_at']!, _notifiedAtMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('server_version')) {
      context.handle(
        _serverVersionMeta,
        serverVersion.isAcceptableOrUnknown(
          data['server_version']!,
          _serverVersionMeta,
        ),
      );
    }
    if (data.containsKey('sync_dirty')) {
      context.handle(
        _syncDirtyMeta,
        syncDirty.isAcceptableOrUnknown(data['sync_dirty']!, _syncDirtyMeta),
      );
    }
    if (data.containsKey('last_modified_by')) {
      context.handle(
        _lastModifiedByMeta,
        lastModifiedBy.isAcceptableOrUnknown(
          data['last_modified_by']!,
          _lastModifiedByMeta,
        ),
      );
    }
    if (data.containsKey('color_key')) {
      context.handle(
        _colorKeyMeta,
        colorKey.isAcceptableOrUnknown(data['color_key']!, _colorKeyMeta),
      );
    }
    if (data.containsKey('goal_id')) {
      context.handle(
        _goalIdMeta,
        goalId.isAcceptableOrUnknown(data['goal_id']!, _goalIdMeta),
      );
    }
    if (data.containsKey('plan_revision_id')) {
      context.handle(
        _planRevisionIdMeta,
        planRevisionId.isAcceptableOrUnknown(
          data['plan_revision_id']!,
          _planRevisionIdMeta,
        ),
      );
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TaskRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TaskRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_id'],
      ),
      granularity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}granularity'],
      )!,
      periodKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}period_key'],
      )!,
      originalPeriodKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_period_key'],
      )!,
      deferCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}defer_count'],
      )!,
      startMinute: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}start_minute'],
      ),
      endMinute: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}end_minute'],
      ),
      remindOffsetMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}remind_offset_minutes'],
      ),
      notifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}notified_at'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}status'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}completed_at'],
      ),
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      serverVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_version'],
      )!,
      syncDirty: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_dirty'],
      )!,
      lastModifiedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_modified_by'],
      ),
      colorKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_key'],
      ),
      goalId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}goal_id'],
      ),
      planRevisionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}plan_revision_id'],
      ),
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}archived_at'],
      ),
    );
  }

  @override
  $TasksTable createAlias(String alias) {
    return $TasksTable(attachedDatabase, alias);
  }
}

class TaskRow extends DataClass implements Insertable<TaskRow> {
  final String id;
  final String title;
  final String? note;
  final String? parentId;
  final int granularity;
  final String periodKey;
  final String originalPeriodKey;
  final int deferCount;
  final int? startMinute;
  final int? endMinute;
  final int? remindOffsetMinutes;
  final int? notifiedAt;
  final int status;
  final double sortOrder;
  final int createdAt;
  final int updatedAt;
  final int? completedAt;
  final int? deletedAt;
  final int serverVersion;
  final int syncDirty;
  final String? lastModifiedBy;
  final String? colorKey;
  final String? goalId;
  final String? planRevisionId;
  final int? archivedAt;
  const TaskRow({
    required this.id,
    required this.title,
    this.note,
    this.parentId,
    required this.granularity,
    required this.periodKey,
    required this.originalPeriodKey,
    required this.deferCount,
    this.startMinute,
    this.endMinute,
    this.remindOffsetMinutes,
    this.notifiedAt,
    required this.status,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.deletedAt,
    required this.serverVersion,
    required this.syncDirty,
    this.lastModifiedBy,
    this.colorKey,
    this.goalId,
    this.planRevisionId,
    this.archivedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<String>(parentId);
    }
    map['granularity'] = Variable<int>(granularity);
    map['period_key'] = Variable<String>(periodKey);
    map['original_period_key'] = Variable<String>(originalPeriodKey);
    map['defer_count'] = Variable<int>(deferCount);
    if (!nullToAbsent || startMinute != null) {
      map['start_minute'] = Variable<int>(startMinute);
    }
    if (!nullToAbsent || endMinute != null) {
      map['end_minute'] = Variable<int>(endMinute);
    }
    if (!nullToAbsent || remindOffsetMinutes != null) {
      map['remind_offset_minutes'] = Variable<int>(remindOffsetMinutes);
    }
    if (!nullToAbsent || notifiedAt != null) {
      map['notified_at'] = Variable<int>(notifiedAt);
    }
    map['status'] = Variable<int>(status);
    map['sort_order'] = Variable<double>(sortOrder);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<int>(completedAt);
    }
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['server_version'] = Variable<int>(serverVersion);
    map['sync_dirty'] = Variable<int>(syncDirty);
    if (!nullToAbsent || lastModifiedBy != null) {
      map['last_modified_by'] = Variable<String>(lastModifiedBy);
    }
    if (!nullToAbsent || colorKey != null) {
      map['color_key'] = Variable<String>(colorKey);
    }
    if (!nullToAbsent || goalId != null) {
      map['goal_id'] = Variable<String>(goalId);
    }
    if (!nullToAbsent || planRevisionId != null) {
      map['plan_revision_id'] = Variable<String>(planRevisionId);
    }
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<int>(archivedAt);
    }
    return map;
  }

  TasksCompanion toCompanion(bool nullToAbsent) {
    return TasksCompanion(
      id: Value(id),
      title: Value(title),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      granularity: Value(granularity),
      periodKey: Value(periodKey),
      originalPeriodKey: Value(originalPeriodKey),
      deferCount: Value(deferCount),
      startMinute: startMinute == null && nullToAbsent
          ? const Value.absent()
          : Value(startMinute),
      endMinute: endMinute == null && nullToAbsent
          ? const Value.absent()
          : Value(endMinute),
      remindOffsetMinutes: remindOffsetMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(remindOffsetMinutes),
      notifiedAt: notifiedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(notifiedAt),
      status: Value(status),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      serverVersion: Value(serverVersion),
      syncDirty: Value(syncDirty),
      lastModifiedBy: lastModifiedBy == null && nullToAbsent
          ? const Value.absent()
          : Value(lastModifiedBy),
      colorKey: colorKey == null && nullToAbsent
          ? const Value.absent()
          : Value(colorKey),
      goalId: goalId == null && nullToAbsent
          ? const Value.absent()
          : Value(goalId),
      planRevisionId: planRevisionId == null && nullToAbsent
          ? const Value.absent()
          : Value(planRevisionId),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
    );
  }

  factory TaskRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TaskRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      note: serializer.fromJson<String?>(json['note']),
      parentId: serializer.fromJson<String?>(json['parentId']),
      granularity: serializer.fromJson<int>(json['granularity']),
      periodKey: serializer.fromJson<String>(json['periodKey']),
      originalPeriodKey: serializer.fromJson<String>(json['originalPeriodKey']),
      deferCount: serializer.fromJson<int>(json['deferCount']),
      startMinute: serializer.fromJson<int?>(json['startMinute']),
      endMinute: serializer.fromJson<int?>(json['endMinute']),
      remindOffsetMinutes: serializer.fromJson<int?>(
        json['remindOffsetMinutes'],
      ),
      notifiedAt: serializer.fromJson<int?>(json['notifiedAt']),
      status: serializer.fromJson<int>(json['status']),
      sortOrder: serializer.fromJson<double>(json['sortOrder']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      completedAt: serializer.fromJson<int?>(json['completedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      serverVersion: serializer.fromJson<int>(json['serverVersion']),
      syncDirty: serializer.fromJson<int>(json['syncDirty']),
      lastModifiedBy: serializer.fromJson<String?>(json['lastModifiedBy']),
      colorKey: serializer.fromJson<String?>(json['colorKey']),
      goalId: serializer.fromJson<String?>(json['goalId']),
      planRevisionId: serializer.fromJson<String?>(json['planRevisionId']),
      archivedAt: serializer.fromJson<int?>(json['archivedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'note': serializer.toJson<String?>(note),
      'parentId': serializer.toJson<String?>(parentId),
      'granularity': serializer.toJson<int>(granularity),
      'periodKey': serializer.toJson<String>(periodKey),
      'originalPeriodKey': serializer.toJson<String>(originalPeriodKey),
      'deferCount': serializer.toJson<int>(deferCount),
      'startMinute': serializer.toJson<int?>(startMinute),
      'endMinute': serializer.toJson<int?>(endMinute),
      'remindOffsetMinutes': serializer.toJson<int?>(remindOffsetMinutes),
      'notifiedAt': serializer.toJson<int?>(notifiedAt),
      'status': serializer.toJson<int>(status),
      'sortOrder': serializer.toJson<double>(sortOrder),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'completedAt': serializer.toJson<int?>(completedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'serverVersion': serializer.toJson<int>(serverVersion),
      'syncDirty': serializer.toJson<int>(syncDirty),
      'lastModifiedBy': serializer.toJson<String?>(lastModifiedBy),
      'colorKey': serializer.toJson<String?>(colorKey),
      'goalId': serializer.toJson<String?>(goalId),
      'planRevisionId': serializer.toJson<String?>(planRevisionId),
      'archivedAt': serializer.toJson<int?>(archivedAt),
    };
  }

  TaskRow copyWith({
    String? id,
    String? title,
    Value<String?> note = const Value.absent(),
    Value<String?> parentId = const Value.absent(),
    int? granularity,
    String? periodKey,
    String? originalPeriodKey,
    int? deferCount,
    Value<int?> startMinute = const Value.absent(),
    Value<int?> endMinute = const Value.absent(),
    Value<int?> remindOffsetMinutes = const Value.absent(),
    Value<int?> notifiedAt = const Value.absent(),
    int? status,
    double? sortOrder,
    int? createdAt,
    int? updatedAt,
    Value<int?> completedAt = const Value.absent(),
    Value<int?> deletedAt = const Value.absent(),
    int? serverVersion,
    int? syncDirty,
    Value<String?> lastModifiedBy = const Value.absent(),
    Value<String?> colorKey = const Value.absent(),
    Value<String?> goalId = const Value.absent(),
    Value<String?> planRevisionId = const Value.absent(),
    Value<int?> archivedAt = const Value.absent(),
  }) => TaskRow(
    id: id ?? this.id,
    title: title ?? this.title,
    note: note.present ? note.value : this.note,
    parentId: parentId.present ? parentId.value : this.parentId,
    granularity: granularity ?? this.granularity,
    periodKey: periodKey ?? this.periodKey,
    originalPeriodKey: originalPeriodKey ?? this.originalPeriodKey,
    deferCount: deferCount ?? this.deferCount,
    startMinute: startMinute.present ? startMinute.value : this.startMinute,
    endMinute: endMinute.present ? endMinute.value : this.endMinute,
    remindOffsetMinutes: remindOffsetMinutes.present
        ? remindOffsetMinutes.value
        : this.remindOffsetMinutes,
    notifiedAt: notifiedAt.present ? notifiedAt.value : this.notifiedAt,
    status: status ?? this.status,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    serverVersion: serverVersion ?? this.serverVersion,
    syncDirty: syncDirty ?? this.syncDirty,
    lastModifiedBy: lastModifiedBy.present
        ? lastModifiedBy.value
        : this.lastModifiedBy,
    colorKey: colorKey.present ? colorKey.value : this.colorKey,
    goalId: goalId.present ? goalId.value : this.goalId,
    planRevisionId: planRevisionId.present
        ? planRevisionId.value
        : this.planRevisionId,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
  );
  TaskRow copyWithCompanion(TasksCompanion data) {
    return TaskRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      note: data.note.present ? data.note.value : this.note,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      granularity: data.granularity.present
          ? data.granularity.value
          : this.granularity,
      periodKey: data.periodKey.present ? data.periodKey.value : this.periodKey,
      originalPeriodKey: data.originalPeriodKey.present
          ? data.originalPeriodKey.value
          : this.originalPeriodKey,
      deferCount: data.deferCount.present
          ? data.deferCount.value
          : this.deferCount,
      startMinute: data.startMinute.present
          ? data.startMinute.value
          : this.startMinute,
      endMinute: data.endMinute.present ? data.endMinute.value : this.endMinute,
      remindOffsetMinutes: data.remindOffsetMinutes.present
          ? data.remindOffsetMinutes.value
          : this.remindOffsetMinutes,
      notifiedAt: data.notifiedAt.present
          ? data.notifiedAt.value
          : this.notifiedAt,
      status: data.status.present ? data.status.value : this.status,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      serverVersion: data.serverVersion.present
          ? data.serverVersion.value
          : this.serverVersion,
      syncDirty: data.syncDirty.present ? data.syncDirty.value : this.syncDirty,
      lastModifiedBy: data.lastModifiedBy.present
          ? data.lastModifiedBy.value
          : this.lastModifiedBy,
      colorKey: data.colorKey.present ? data.colorKey.value : this.colorKey,
      goalId: data.goalId.present ? data.goalId.value : this.goalId,
      planRevisionId: data.planRevisionId.present
          ? data.planRevisionId.value
          : this.planRevisionId,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TaskRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('note: $note, ')
          ..write('parentId: $parentId, ')
          ..write('granularity: $granularity, ')
          ..write('periodKey: $periodKey, ')
          ..write('originalPeriodKey: $originalPeriodKey, ')
          ..write('deferCount: $deferCount, ')
          ..write('startMinute: $startMinute, ')
          ..write('endMinute: $endMinute, ')
          ..write('remindOffsetMinutes: $remindOffsetMinutes, ')
          ..write('notifiedAt: $notifiedAt, ')
          ..write('status: $status, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('syncDirty: $syncDirty, ')
          ..write('lastModifiedBy: $lastModifiedBy, ')
          ..write('colorKey: $colorKey, ')
          ..write('goalId: $goalId, ')
          ..write('planRevisionId: $planRevisionId, ')
          ..write('archivedAt: $archivedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    title,
    note,
    parentId,
    granularity,
    periodKey,
    originalPeriodKey,
    deferCount,
    startMinute,
    endMinute,
    remindOffsetMinutes,
    notifiedAt,
    status,
    sortOrder,
    createdAt,
    updatedAt,
    completedAt,
    deletedAt,
    serverVersion,
    syncDirty,
    lastModifiedBy,
    colorKey,
    goalId,
    planRevisionId,
    archivedAt,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TaskRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.note == this.note &&
          other.parentId == this.parentId &&
          other.granularity == this.granularity &&
          other.periodKey == this.periodKey &&
          other.originalPeriodKey == this.originalPeriodKey &&
          other.deferCount == this.deferCount &&
          other.startMinute == this.startMinute &&
          other.endMinute == this.endMinute &&
          other.remindOffsetMinutes == this.remindOffsetMinutes &&
          other.notifiedAt == this.notifiedAt &&
          other.status == this.status &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.completedAt == this.completedAt &&
          other.deletedAt == this.deletedAt &&
          other.serverVersion == this.serverVersion &&
          other.syncDirty == this.syncDirty &&
          other.lastModifiedBy == this.lastModifiedBy &&
          other.colorKey == this.colorKey &&
          other.goalId == this.goalId &&
          other.planRevisionId == this.planRevisionId &&
          other.archivedAt == this.archivedAt);
}

class TasksCompanion extends UpdateCompanion<TaskRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<String?> note;
  final Value<String?> parentId;
  final Value<int> granularity;
  final Value<String> periodKey;
  final Value<String> originalPeriodKey;
  final Value<int> deferCount;
  final Value<int?> startMinute;
  final Value<int?> endMinute;
  final Value<int?> remindOffsetMinutes;
  final Value<int?> notifiedAt;
  final Value<int> status;
  final Value<double> sortOrder;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> completedAt;
  final Value<int?> deletedAt;
  final Value<int> serverVersion;
  final Value<int> syncDirty;
  final Value<String?> lastModifiedBy;
  final Value<String?> colorKey;
  final Value<String?> goalId;
  final Value<String?> planRevisionId;
  final Value<int?> archivedAt;
  final Value<int> rowid;
  const TasksCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.note = const Value.absent(),
    this.parentId = const Value.absent(),
    this.granularity = const Value.absent(),
    this.periodKey = const Value.absent(),
    this.originalPeriodKey = const Value.absent(),
    this.deferCount = const Value.absent(),
    this.startMinute = const Value.absent(),
    this.endMinute = const Value.absent(),
    this.remindOffsetMinutes = const Value.absent(),
    this.notifiedAt = const Value.absent(),
    this.status = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.serverVersion = const Value.absent(),
    this.syncDirty = const Value.absent(),
    this.lastModifiedBy = const Value.absent(),
    this.colorKey = const Value.absent(),
    this.goalId = const Value.absent(),
    this.planRevisionId = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TasksCompanion.insert({
    required String id,
    required String title,
    this.note = const Value.absent(),
    this.parentId = const Value.absent(),
    required int granularity,
    required String periodKey,
    required String originalPeriodKey,
    this.deferCount = const Value.absent(),
    this.startMinute = const Value.absent(),
    this.endMinute = const Value.absent(),
    this.remindOffsetMinutes = const Value.absent(),
    this.notifiedAt = const Value.absent(),
    this.status = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.completedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.serverVersion = const Value.absent(),
    this.syncDirty = const Value.absent(),
    this.lastModifiedBy = const Value.absent(),
    this.colorKey = const Value.absent(),
    this.goalId = const Value.absent(),
    this.planRevisionId = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       granularity = Value(granularity),
       periodKey = Value(periodKey),
       originalPeriodKey = Value(originalPeriodKey),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<TaskRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? note,
    Expression<String>? parentId,
    Expression<int>? granularity,
    Expression<String>? periodKey,
    Expression<String>? originalPeriodKey,
    Expression<int>? deferCount,
    Expression<int>? startMinute,
    Expression<int>? endMinute,
    Expression<int>? remindOffsetMinutes,
    Expression<int>? notifiedAt,
    Expression<int>? status,
    Expression<double>? sortOrder,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? completedAt,
    Expression<int>? deletedAt,
    Expression<int>? serverVersion,
    Expression<int>? syncDirty,
    Expression<String>? lastModifiedBy,
    Expression<String>? colorKey,
    Expression<String>? goalId,
    Expression<String>? planRevisionId,
    Expression<int>? archivedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (note != null) 'note': note,
      if (parentId != null) 'parent_id': parentId,
      if (granularity != null) 'granularity': granularity,
      if (periodKey != null) 'period_key': periodKey,
      if (originalPeriodKey != null) 'original_period_key': originalPeriodKey,
      if (deferCount != null) 'defer_count': deferCount,
      if (startMinute != null) 'start_minute': startMinute,
      if (endMinute != null) 'end_minute': endMinute,
      if (remindOffsetMinutes != null)
        'remind_offset_minutes': remindOffsetMinutes,
      if (notifiedAt != null) 'notified_at': notifiedAt,
      if (status != null) 'status': status,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (completedAt != null) 'completed_at': completedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (serverVersion != null) 'server_version': serverVersion,
      if (syncDirty != null) 'sync_dirty': syncDirty,
      if (lastModifiedBy != null) 'last_modified_by': lastModifiedBy,
      if (colorKey != null) 'color_key': colorKey,
      if (goalId != null) 'goal_id': goalId,
      if (planRevisionId != null) 'plan_revision_id': planRevisionId,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TasksCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String?>? note,
    Value<String?>? parentId,
    Value<int>? granularity,
    Value<String>? periodKey,
    Value<String>? originalPeriodKey,
    Value<int>? deferCount,
    Value<int?>? startMinute,
    Value<int?>? endMinute,
    Value<int?>? remindOffsetMinutes,
    Value<int?>? notifiedAt,
    Value<int>? status,
    Value<double>? sortOrder,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? completedAt,
    Value<int?>? deletedAt,
    Value<int>? serverVersion,
    Value<int>? syncDirty,
    Value<String?>? lastModifiedBy,
    Value<String?>? colorKey,
    Value<String?>? goalId,
    Value<String?>? planRevisionId,
    Value<int?>? archivedAt,
    Value<int>? rowid,
  }) {
    return TasksCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      note: note ?? this.note,
      parentId: parentId ?? this.parentId,
      granularity: granularity ?? this.granularity,
      periodKey: periodKey ?? this.periodKey,
      originalPeriodKey: originalPeriodKey ?? this.originalPeriodKey,
      deferCount: deferCount ?? this.deferCount,
      startMinute: startMinute ?? this.startMinute,
      endMinute: endMinute ?? this.endMinute,
      remindOffsetMinutes: remindOffsetMinutes ?? this.remindOffsetMinutes,
      notifiedAt: notifiedAt ?? this.notifiedAt,
      status: status ?? this.status,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      serverVersion: serverVersion ?? this.serverVersion,
      syncDirty: syncDirty ?? this.syncDirty,
      lastModifiedBy: lastModifiedBy ?? this.lastModifiedBy,
      colorKey: colorKey ?? this.colorKey,
      goalId: goalId ?? this.goalId,
      planRevisionId: planRevisionId ?? this.planRevisionId,
      archivedAt: archivedAt ?? this.archivedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<String>(parentId.value);
    }
    if (granularity.present) {
      map['granularity'] = Variable<int>(granularity.value);
    }
    if (periodKey.present) {
      map['period_key'] = Variable<String>(periodKey.value);
    }
    if (originalPeriodKey.present) {
      map['original_period_key'] = Variable<String>(originalPeriodKey.value);
    }
    if (deferCount.present) {
      map['defer_count'] = Variable<int>(deferCount.value);
    }
    if (startMinute.present) {
      map['start_minute'] = Variable<int>(startMinute.value);
    }
    if (endMinute.present) {
      map['end_minute'] = Variable<int>(endMinute.value);
    }
    if (remindOffsetMinutes.present) {
      map['remind_offset_minutes'] = Variable<int>(remindOffsetMinutes.value);
    }
    if (notifiedAt.present) {
      map['notified_at'] = Variable<int>(notifiedAt.value);
    }
    if (status.present) {
      map['status'] = Variable<int>(status.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<double>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<int>(completedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (serverVersion.present) {
      map['server_version'] = Variable<int>(serverVersion.value);
    }
    if (syncDirty.present) {
      map['sync_dirty'] = Variable<int>(syncDirty.value);
    }
    if (lastModifiedBy.present) {
      map['last_modified_by'] = Variable<String>(lastModifiedBy.value);
    }
    if (colorKey.present) {
      map['color_key'] = Variable<String>(colorKey.value);
    }
    if (goalId.present) {
      map['goal_id'] = Variable<String>(goalId.value);
    }
    if (planRevisionId.present) {
      map['plan_revision_id'] = Variable<String>(planRevisionId.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<int>(archivedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TasksCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('note: $note, ')
          ..write('parentId: $parentId, ')
          ..write('granularity: $granularity, ')
          ..write('periodKey: $periodKey, ')
          ..write('originalPeriodKey: $originalPeriodKey, ')
          ..write('deferCount: $deferCount, ')
          ..write('startMinute: $startMinute, ')
          ..write('endMinute: $endMinute, ')
          ..write('remindOffsetMinutes: $remindOffsetMinutes, ')
          ..write('notifiedAt: $notifiedAt, ')
          ..write('status: $status, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('syncDirty: $syncDirty, ')
          ..write('lastModifiedBy: $lastModifiedBy, ')
          ..write('colorKey: $colorKey, ')
          ..write('goalId: $goalId, ')
          ..write('planRevisionId: $planRevisionId, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PlanEventsTable extends PlanEvents
    with TableInfo<$PlanEventsTable, PlanEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlanEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<String> taskId = GeneratedColumn<String>(
    'task_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tasks (id)',
    ),
  );
  static const VerificationMeta _previousIdMeta = const VerificationMeta(
    'previousId',
  );
  @override
  late final GeneratedColumn<String> previousId = GeneratedColumn<String>(
    'previous_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES plan_events (id)',
    ),
  );
  static const VerificationMeta _actionMeta = const VerificationMeta('action');
  @override
  late final GeneratedColumn<String> action = GeneratedColumn<String>(
    'action',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  @override
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _localDayMeta = const VerificationMeta(
    'localDay',
  );
  @override
  late final GeneratedColumn<String> localDay = GeneratedColumn<String>(
    'local_day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parentPathMeta = const VerificationMeta(
    'parentPath',
  );
  @override
  late final GeneratedColumn<String> parentPath = GeneratedColumn<String>(
    'parent_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fromPeriodMeta = const VerificationMeta(
    'fromPeriod',
  );
  @override
  late final GeneratedColumn<String> fromPeriod = GeneratedColumn<String>(
    'from_period',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _toPeriodMeta = const VerificationMeta(
    'toPeriod',
  );
  @override
  late final GeneratedColumn<String> toPeriod = GeneratedColumn<String>(
    'to_period',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _beforeScheduleMeta = const VerificationMeta(
    'beforeSchedule',
  );
  @override
  late final GeneratedColumn<String> beforeSchedule = GeneratedColumn<String>(
    'before_schedule',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _afterScheduleMeta = const VerificationMeta(
    'afterSchedule',
  );
  @override
  late final GeneratedColumn<String> afterSchedule = GeneratedColumn<String>(
    'after_schedule',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _beforeStatusMeta = const VerificationMeta(
    'beforeStatus',
  );
  @override
  late final GeneratedColumn<int> beforeStatus = GeneratedColumn<int>(
    'before_status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _afterStatusMeta = const VerificationMeta(
    'afterStatus',
  );
  @override
  late final GeneratedColumn<int> afterStatus = GeneratedColumn<int>(
    'after_status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _operationIdMeta = const VerificationMeta(
    'operationId',
  );
  @override
  late final GeneratedColumn<String> operationId = GeneratedColumn<String>(
    'operation_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _afterTitleMeta = const VerificationMeta(
    'afterTitle',
  );
  @override
  late final GeneratedColumn<String> afterTitle = GeneratedColumn<String>(
    'after_title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _afterParentPathMeta = const VerificationMeta(
    'afterParentPath',
  );
  @override
  late final GeneratedColumn<String> afterParentPath = GeneratedColumn<String>(
    'after_parent_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _beforeArchivedAtMeta = const VerificationMeta(
    'beforeArchivedAt',
  );
  @override
  late final GeneratedColumn<int> beforeArchivedAt = GeneratedColumn<int>(
    'before_archived_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _afterArchivedAtMeta = const VerificationMeta(
    'afterArchivedAt',
  );
  @override
  late final GeneratedColumn<int> afterArchivedAt = GeneratedColumn<int>(
    'after_archived_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    taskId,
    previousId,
    action,
    occurredAt,
    localDay,
    title,
    parentPath,
    fromPeriod,
    toPeriod,
    beforeSchedule,
    afterSchedule,
    beforeStatus,
    afterStatus,
    operationId,
    afterTitle,
    afterParentPath,
    beforeArchivedAt,
    afterArchivedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'plan_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlanEventRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    } else if (isInserting) {
      context.missing(_taskIdMeta);
    }
    if (data.containsKey('previous_id')) {
      context.handle(
        _previousIdMeta,
        previousId.isAcceptableOrUnknown(data['previous_id']!, _previousIdMeta),
      );
    }
    if (data.containsKey('action')) {
      context.handle(
        _actionMeta,
        action.isAcceptableOrUnknown(data['action']!, _actionMeta),
      );
    } else if (isInserting) {
      context.missing(_actionMeta);
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('local_day')) {
      context.handle(
        _localDayMeta,
        localDay.isAcceptableOrUnknown(data['local_day']!, _localDayMeta),
      );
    } else if (isInserting) {
      context.missing(_localDayMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('parent_path')) {
      context.handle(
        _parentPathMeta,
        parentPath.isAcceptableOrUnknown(data['parent_path']!, _parentPathMeta),
      );
    } else if (isInserting) {
      context.missing(_parentPathMeta);
    }
    if (data.containsKey('from_period')) {
      context.handle(
        _fromPeriodMeta,
        fromPeriod.isAcceptableOrUnknown(data['from_period']!, _fromPeriodMeta),
      );
    } else if (isInserting) {
      context.missing(_fromPeriodMeta);
    }
    if (data.containsKey('to_period')) {
      context.handle(
        _toPeriodMeta,
        toPeriod.isAcceptableOrUnknown(data['to_period']!, _toPeriodMeta),
      );
    } else if (isInserting) {
      context.missing(_toPeriodMeta);
    }
    if (data.containsKey('before_schedule')) {
      context.handle(
        _beforeScheduleMeta,
        beforeSchedule.isAcceptableOrUnknown(
          data['before_schedule']!,
          _beforeScheduleMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_beforeScheduleMeta);
    }
    if (data.containsKey('after_schedule')) {
      context.handle(
        _afterScheduleMeta,
        afterSchedule.isAcceptableOrUnknown(
          data['after_schedule']!,
          _afterScheduleMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_afterScheduleMeta);
    }
    if (data.containsKey('before_status')) {
      context.handle(
        _beforeStatusMeta,
        beforeStatus.isAcceptableOrUnknown(
          data['before_status']!,
          _beforeStatusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_beforeStatusMeta);
    }
    if (data.containsKey('after_status')) {
      context.handle(
        _afterStatusMeta,
        afterStatus.isAcceptableOrUnknown(
          data['after_status']!,
          _afterStatusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_afterStatusMeta);
    }
    if (data.containsKey('operation_id')) {
      context.handle(
        _operationIdMeta,
        operationId.isAcceptableOrUnknown(
          data['operation_id']!,
          _operationIdMeta,
        ),
      );
    }
    if (data.containsKey('after_title')) {
      context.handle(
        _afterTitleMeta,
        afterTitle.isAcceptableOrUnknown(data['after_title']!, _afterTitleMeta),
      );
    }
    if (data.containsKey('after_parent_path')) {
      context.handle(
        _afterParentPathMeta,
        afterParentPath.isAcceptableOrUnknown(
          data['after_parent_path']!,
          _afterParentPathMeta,
        ),
      );
    }
    if (data.containsKey('before_archived_at')) {
      context.handle(
        _beforeArchivedAtMeta,
        beforeArchivedAt.isAcceptableOrUnknown(
          data['before_archived_at']!,
          _beforeArchivedAtMeta,
        ),
      );
    }
    if (data.containsKey('after_archived_at')) {
      context.handle(
        _afterArchivedAtMeta,
        afterArchivedAt.isAcceptableOrUnknown(
          data['after_archived_at']!,
          _afterArchivedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlanEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlanEventRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_id'],
      )!,
      previousId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}previous_id'],
      ),
      action: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}action'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      localDay: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_day'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      parentPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_path'],
      )!,
      fromPeriod: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}from_period'],
      )!,
      toPeriod: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}to_period'],
      )!,
      beforeSchedule: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}before_schedule'],
      )!,
      afterSchedule: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}after_schedule'],
      )!,
      beforeStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}before_status'],
      )!,
      afterStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}after_status'],
      )!,
      operationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_id'],
      ),
      afterTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}after_title'],
      ),
      afterParentPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}after_parent_path'],
      ),
      beforeArchivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}before_archived_at'],
      ),
      afterArchivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}after_archived_at'],
      ),
    );
  }

  @override
  $PlanEventsTable createAlias(String alias) {
    return $PlanEventsTable(attachedDatabase, alias);
  }
}

class PlanEventRow extends DataClass implements Insertable<PlanEventRow> {
  final String id;
  final String taskId;
  final String? previousId;
  final String action;
  final int occurredAt;
  final String localDay;
  final String title;
  final String parentPath;
  final String fromPeriod;
  final String toPeriod;
  final String beforeSchedule;
  final String afterSchedule;
  final int beforeStatus;
  final int afterStatus;
  final String? operationId;
  final String? afterTitle;
  final String? afterParentPath;
  final int? beforeArchivedAt;
  final int? afterArchivedAt;
  const PlanEventRow({
    required this.id,
    required this.taskId,
    this.previousId,
    required this.action,
    required this.occurredAt,
    required this.localDay,
    required this.title,
    required this.parentPath,
    required this.fromPeriod,
    required this.toPeriod,
    required this.beforeSchedule,
    required this.afterSchedule,
    required this.beforeStatus,
    required this.afterStatus,
    this.operationId,
    this.afterTitle,
    this.afterParentPath,
    this.beforeArchivedAt,
    this.afterArchivedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['task_id'] = Variable<String>(taskId);
    if (!nullToAbsent || previousId != null) {
      map['previous_id'] = Variable<String>(previousId);
    }
    map['action'] = Variable<String>(action);
    map['occurred_at'] = Variable<int>(occurredAt);
    map['local_day'] = Variable<String>(localDay);
    map['title'] = Variable<String>(title);
    map['parent_path'] = Variable<String>(parentPath);
    map['from_period'] = Variable<String>(fromPeriod);
    map['to_period'] = Variable<String>(toPeriod);
    map['before_schedule'] = Variable<String>(beforeSchedule);
    map['after_schedule'] = Variable<String>(afterSchedule);
    map['before_status'] = Variable<int>(beforeStatus);
    map['after_status'] = Variable<int>(afterStatus);
    if (!nullToAbsent || operationId != null) {
      map['operation_id'] = Variable<String>(operationId);
    }
    if (!nullToAbsent || afterTitle != null) {
      map['after_title'] = Variable<String>(afterTitle);
    }
    if (!nullToAbsent || afterParentPath != null) {
      map['after_parent_path'] = Variable<String>(afterParentPath);
    }
    if (!nullToAbsent || beforeArchivedAt != null) {
      map['before_archived_at'] = Variable<int>(beforeArchivedAt);
    }
    if (!nullToAbsent || afterArchivedAt != null) {
      map['after_archived_at'] = Variable<int>(afterArchivedAt);
    }
    return map;
  }

  PlanEventsCompanion toCompanion(bool nullToAbsent) {
    return PlanEventsCompanion(
      id: Value(id),
      taskId: Value(taskId),
      previousId: previousId == null && nullToAbsent
          ? const Value.absent()
          : Value(previousId),
      action: Value(action),
      occurredAt: Value(occurredAt),
      localDay: Value(localDay),
      title: Value(title),
      parentPath: Value(parentPath),
      fromPeriod: Value(fromPeriod),
      toPeriod: Value(toPeriod),
      beforeSchedule: Value(beforeSchedule),
      afterSchedule: Value(afterSchedule),
      beforeStatus: Value(beforeStatus),
      afterStatus: Value(afterStatus),
      operationId: operationId == null && nullToAbsent
          ? const Value.absent()
          : Value(operationId),
      afterTitle: afterTitle == null && nullToAbsent
          ? const Value.absent()
          : Value(afterTitle),
      afterParentPath: afterParentPath == null && nullToAbsent
          ? const Value.absent()
          : Value(afterParentPath),
      beforeArchivedAt: beforeArchivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(beforeArchivedAt),
      afterArchivedAt: afterArchivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(afterArchivedAt),
    );
  }

  factory PlanEventRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlanEventRow(
      id: serializer.fromJson<String>(json['id']),
      taskId: serializer.fromJson<String>(json['taskId']),
      previousId: serializer.fromJson<String?>(json['previousId']),
      action: serializer.fromJson<String>(json['action']),
      occurredAt: serializer.fromJson<int>(json['occurredAt']),
      localDay: serializer.fromJson<String>(json['localDay']),
      title: serializer.fromJson<String>(json['title']),
      parentPath: serializer.fromJson<String>(json['parentPath']),
      fromPeriod: serializer.fromJson<String>(json['fromPeriod']),
      toPeriod: serializer.fromJson<String>(json['toPeriod']),
      beforeSchedule: serializer.fromJson<String>(json['beforeSchedule']),
      afterSchedule: serializer.fromJson<String>(json['afterSchedule']),
      beforeStatus: serializer.fromJson<int>(json['beforeStatus']),
      afterStatus: serializer.fromJson<int>(json['afterStatus']),
      operationId: serializer.fromJson<String?>(json['operationId']),
      afterTitle: serializer.fromJson<String?>(json['afterTitle']),
      afterParentPath: serializer.fromJson<String?>(json['afterParentPath']),
      beforeArchivedAt: serializer.fromJson<int?>(json['beforeArchivedAt']),
      afterArchivedAt: serializer.fromJson<int?>(json['afterArchivedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'taskId': serializer.toJson<String>(taskId),
      'previousId': serializer.toJson<String?>(previousId),
      'action': serializer.toJson<String>(action),
      'occurredAt': serializer.toJson<int>(occurredAt),
      'localDay': serializer.toJson<String>(localDay),
      'title': serializer.toJson<String>(title),
      'parentPath': serializer.toJson<String>(parentPath),
      'fromPeriod': serializer.toJson<String>(fromPeriod),
      'toPeriod': serializer.toJson<String>(toPeriod),
      'beforeSchedule': serializer.toJson<String>(beforeSchedule),
      'afterSchedule': serializer.toJson<String>(afterSchedule),
      'beforeStatus': serializer.toJson<int>(beforeStatus),
      'afterStatus': serializer.toJson<int>(afterStatus),
      'operationId': serializer.toJson<String?>(operationId),
      'afterTitle': serializer.toJson<String?>(afterTitle),
      'afterParentPath': serializer.toJson<String?>(afterParentPath),
      'beforeArchivedAt': serializer.toJson<int?>(beforeArchivedAt),
      'afterArchivedAt': serializer.toJson<int?>(afterArchivedAt),
    };
  }

  PlanEventRow copyWith({
    String? id,
    String? taskId,
    Value<String?> previousId = const Value.absent(),
    String? action,
    int? occurredAt,
    String? localDay,
    String? title,
    String? parentPath,
    String? fromPeriod,
    String? toPeriod,
    String? beforeSchedule,
    String? afterSchedule,
    int? beforeStatus,
    int? afterStatus,
    Value<String?> operationId = const Value.absent(),
    Value<String?> afterTitle = const Value.absent(),
    Value<String?> afterParentPath = const Value.absent(),
    Value<int?> beforeArchivedAt = const Value.absent(),
    Value<int?> afterArchivedAt = const Value.absent(),
  }) => PlanEventRow(
    id: id ?? this.id,
    taskId: taskId ?? this.taskId,
    previousId: previousId.present ? previousId.value : this.previousId,
    action: action ?? this.action,
    occurredAt: occurredAt ?? this.occurredAt,
    localDay: localDay ?? this.localDay,
    title: title ?? this.title,
    parentPath: parentPath ?? this.parentPath,
    fromPeriod: fromPeriod ?? this.fromPeriod,
    toPeriod: toPeriod ?? this.toPeriod,
    beforeSchedule: beforeSchedule ?? this.beforeSchedule,
    afterSchedule: afterSchedule ?? this.afterSchedule,
    beforeStatus: beforeStatus ?? this.beforeStatus,
    afterStatus: afterStatus ?? this.afterStatus,
    operationId: operationId.present ? operationId.value : this.operationId,
    afterTitle: afterTitle.present ? afterTitle.value : this.afterTitle,
    afterParentPath: afterParentPath.present
        ? afterParentPath.value
        : this.afterParentPath,
    beforeArchivedAt: beforeArchivedAt.present
        ? beforeArchivedAt.value
        : this.beforeArchivedAt,
    afterArchivedAt: afterArchivedAt.present
        ? afterArchivedAt.value
        : this.afterArchivedAt,
  );
  PlanEventRow copyWithCompanion(PlanEventsCompanion data) {
    return PlanEventRow(
      id: data.id.present ? data.id.value : this.id,
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      previousId: data.previousId.present
          ? data.previousId.value
          : this.previousId,
      action: data.action.present ? data.action.value : this.action,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      localDay: data.localDay.present ? data.localDay.value : this.localDay,
      title: data.title.present ? data.title.value : this.title,
      parentPath: data.parentPath.present
          ? data.parentPath.value
          : this.parentPath,
      fromPeriod: data.fromPeriod.present
          ? data.fromPeriod.value
          : this.fromPeriod,
      toPeriod: data.toPeriod.present ? data.toPeriod.value : this.toPeriod,
      beforeSchedule: data.beforeSchedule.present
          ? data.beforeSchedule.value
          : this.beforeSchedule,
      afterSchedule: data.afterSchedule.present
          ? data.afterSchedule.value
          : this.afterSchedule,
      beforeStatus: data.beforeStatus.present
          ? data.beforeStatus.value
          : this.beforeStatus,
      afterStatus: data.afterStatus.present
          ? data.afterStatus.value
          : this.afterStatus,
      operationId: data.operationId.present
          ? data.operationId.value
          : this.operationId,
      afterTitle: data.afterTitle.present
          ? data.afterTitle.value
          : this.afterTitle,
      afterParentPath: data.afterParentPath.present
          ? data.afterParentPath.value
          : this.afterParentPath,
      beforeArchivedAt: data.beforeArchivedAt.present
          ? data.beforeArchivedAt.value
          : this.beforeArchivedAt,
      afterArchivedAt: data.afterArchivedAt.present
          ? data.afterArchivedAt.value
          : this.afterArchivedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlanEventRow(')
          ..write('id: $id, ')
          ..write('taskId: $taskId, ')
          ..write('previousId: $previousId, ')
          ..write('action: $action, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('localDay: $localDay, ')
          ..write('title: $title, ')
          ..write('parentPath: $parentPath, ')
          ..write('fromPeriod: $fromPeriod, ')
          ..write('toPeriod: $toPeriod, ')
          ..write('beforeSchedule: $beforeSchedule, ')
          ..write('afterSchedule: $afterSchedule, ')
          ..write('beforeStatus: $beforeStatus, ')
          ..write('afterStatus: $afterStatus, ')
          ..write('operationId: $operationId, ')
          ..write('afterTitle: $afterTitle, ')
          ..write('afterParentPath: $afterParentPath, ')
          ..write('beforeArchivedAt: $beforeArchivedAt, ')
          ..write('afterArchivedAt: $afterArchivedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    taskId,
    previousId,
    action,
    occurredAt,
    localDay,
    title,
    parentPath,
    fromPeriod,
    toPeriod,
    beforeSchedule,
    afterSchedule,
    beforeStatus,
    afterStatus,
    operationId,
    afterTitle,
    afterParentPath,
    beforeArchivedAt,
    afterArchivedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlanEventRow &&
          other.id == this.id &&
          other.taskId == this.taskId &&
          other.previousId == this.previousId &&
          other.action == this.action &&
          other.occurredAt == this.occurredAt &&
          other.localDay == this.localDay &&
          other.title == this.title &&
          other.parentPath == this.parentPath &&
          other.fromPeriod == this.fromPeriod &&
          other.toPeriod == this.toPeriod &&
          other.beforeSchedule == this.beforeSchedule &&
          other.afterSchedule == this.afterSchedule &&
          other.beforeStatus == this.beforeStatus &&
          other.afterStatus == this.afterStatus &&
          other.operationId == this.operationId &&
          other.afterTitle == this.afterTitle &&
          other.afterParentPath == this.afterParentPath &&
          other.beforeArchivedAt == this.beforeArchivedAt &&
          other.afterArchivedAt == this.afterArchivedAt);
}

class PlanEventsCompanion extends UpdateCompanion<PlanEventRow> {
  final Value<String> id;
  final Value<String> taskId;
  final Value<String?> previousId;
  final Value<String> action;
  final Value<int> occurredAt;
  final Value<String> localDay;
  final Value<String> title;
  final Value<String> parentPath;
  final Value<String> fromPeriod;
  final Value<String> toPeriod;
  final Value<String> beforeSchedule;
  final Value<String> afterSchedule;
  final Value<int> beforeStatus;
  final Value<int> afterStatus;
  final Value<String?> operationId;
  final Value<String?> afterTitle;
  final Value<String?> afterParentPath;
  final Value<int?> beforeArchivedAt;
  final Value<int?> afterArchivedAt;
  final Value<int> rowid;
  const PlanEventsCompanion({
    this.id = const Value.absent(),
    this.taskId = const Value.absent(),
    this.previousId = const Value.absent(),
    this.action = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.localDay = const Value.absent(),
    this.title = const Value.absent(),
    this.parentPath = const Value.absent(),
    this.fromPeriod = const Value.absent(),
    this.toPeriod = const Value.absent(),
    this.beforeSchedule = const Value.absent(),
    this.afterSchedule = const Value.absent(),
    this.beforeStatus = const Value.absent(),
    this.afterStatus = const Value.absent(),
    this.operationId = const Value.absent(),
    this.afterTitle = const Value.absent(),
    this.afterParentPath = const Value.absent(),
    this.beforeArchivedAt = const Value.absent(),
    this.afterArchivedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PlanEventsCompanion.insert({
    required String id,
    required String taskId,
    this.previousId = const Value.absent(),
    required String action,
    required int occurredAt,
    required String localDay,
    required String title,
    required String parentPath,
    required String fromPeriod,
    required String toPeriod,
    required String beforeSchedule,
    required String afterSchedule,
    required int beforeStatus,
    required int afterStatus,
    this.operationId = const Value.absent(),
    this.afterTitle = const Value.absent(),
    this.afterParentPath = const Value.absent(),
    this.beforeArchivedAt = const Value.absent(),
    this.afterArchivedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       taskId = Value(taskId),
       action = Value(action),
       occurredAt = Value(occurredAt),
       localDay = Value(localDay),
       title = Value(title),
       parentPath = Value(parentPath),
       fromPeriod = Value(fromPeriod),
       toPeriod = Value(toPeriod),
       beforeSchedule = Value(beforeSchedule),
       afterSchedule = Value(afterSchedule),
       beforeStatus = Value(beforeStatus),
       afterStatus = Value(afterStatus);
  static Insertable<PlanEventRow> custom({
    Expression<String>? id,
    Expression<String>? taskId,
    Expression<String>? previousId,
    Expression<String>? action,
    Expression<int>? occurredAt,
    Expression<String>? localDay,
    Expression<String>? title,
    Expression<String>? parentPath,
    Expression<String>? fromPeriod,
    Expression<String>? toPeriod,
    Expression<String>? beforeSchedule,
    Expression<String>? afterSchedule,
    Expression<int>? beforeStatus,
    Expression<int>? afterStatus,
    Expression<String>? operationId,
    Expression<String>? afterTitle,
    Expression<String>? afterParentPath,
    Expression<int>? beforeArchivedAt,
    Expression<int>? afterArchivedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (taskId != null) 'task_id': taskId,
      if (previousId != null) 'previous_id': previousId,
      if (action != null) 'action': action,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (localDay != null) 'local_day': localDay,
      if (title != null) 'title': title,
      if (parentPath != null) 'parent_path': parentPath,
      if (fromPeriod != null) 'from_period': fromPeriod,
      if (toPeriod != null) 'to_period': toPeriod,
      if (beforeSchedule != null) 'before_schedule': beforeSchedule,
      if (afterSchedule != null) 'after_schedule': afterSchedule,
      if (beforeStatus != null) 'before_status': beforeStatus,
      if (afterStatus != null) 'after_status': afterStatus,
      if (operationId != null) 'operation_id': operationId,
      if (afterTitle != null) 'after_title': afterTitle,
      if (afterParentPath != null) 'after_parent_path': afterParentPath,
      if (beforeArchivedAt != null) 'before_archived_at': beforeArchivedAt,
      if (afterArchivedAt != null) 'after_archived_at': afterArchivedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PlanEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? taskId,
    Value<String?>? previousId,
    Value<String>? action,
    Value<int>? occurredAt,
    Value<String>? localDay,
    Value<String>? title,
    Value<String>? parentPath,
    Value<String>? fromPeriod,
    Value<String>? toPeriod,
    Value<String>? beforeSchedule,
    Value<String>? afterSchedule,
    Value<int>? beforeStatus,
    Value<int>? afterStatus,
    Value<String?>? operationId,
    Value<String?>? afterTitle,
    Value<String?>? afterParentPath,
    Value<int?>? beforeArchivedAt,
    Value<int?>? afterArchivedAt,
    Value<int>? rowid,
  }) {
    return PlanEventsCompanion(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      previousId: previousId ?? this.previousId,
      action: action ?? this.action,
      occurredAt: occurredAt ?? this.occurredAt,
      localDay: localDay ?? this.localDay,
      title: title ?? this.title,
      parentPath: parentPath ?? this.parentPath,
      fromPeriod: fromPeriod ?? this.fromPeriod,
      toPeriod: toPeriod ?? this.toPeriod,
      beforeSchedule: beforeSchedule ?? this.beforeSchedule,
      afterSchedule: afterSchedule ?? this.afterSchedule,
      beforeStatus: beforeStatus ?? this.beforeStatus,
      afterStatus: afterStatus ?? this.afterStatus,
      operationId: operationId ?? this.operationId,
      afterTitle: afterTitle ?? this.afterTitle,
      afterParentPath: afterParentPath ?? this.afterParentPath,
      beforeArchivedAt: beforeArchivedAt ?? this.beforeArchivedAt,
      afterArchivedAt: afterArchivedAt ?? this.afterArchivedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (taskId.present) {
      map['task_id'] = Variable<String>(taskId.value);
    }
    if (previousId.present) {
      map['previous_id'] = Variable<String>(previousId.value);
    }
    if (action.present) {
      map['action'] = Variable<String>(action.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<int>(occurredAt.value);
    }
    if (localDay.present) {
      map['local_day'] = Variable<String>(localDay.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (parentPath.present) {
      map['parent_path'] = Variable<String>(parentPath.value);
    }
    if (fromPeriod.present) {
      map['from_period'] = Variable<String>(fromPeriod.value);
    }
    if (toPeriod.present) {
      map['to_period'] = Variable<String>(toPeriod.value);
    }
    if (beforeSchedule.present) {
      map['before_schedule'] = Variable<String>(beforeSchedule.value);
    }
    if (afterSchedule.present) {
      map['after_schedule'] = Variable<String>(afterSchedule.value);
    }
    if (beforeStatus.present) {
      map['before_status'] = Variable<int>(beforeStatus.value);
    }
    if (afterStatus.present) {
      map['after_status'] = Variable<int>(afterStatus.value);
    }
    if (operationId.present) {
      map['operation_id'] = Variable<String>(operationId.value);
    }
    if (afterTitle.present) {
      map['after_title'] = Variable<String>(afterTitle.value);
    }
    if (afterParentPath.present) {
      map['after_parent_path'] = Variable<String>(afterParentPath.value);
    }
    if (beforeArchivedAt.present) {
      map['before_archived_at'] = Variable<int>(beforeArchivedAt.value);
    }
    if (afterArchivedAt.present) {
      map['after_archived_at'] = Variable<int>(afterArchivedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlanEventsCompanion(')
          ..write('id: $id, ')
          ..write('taskId: $taskId, ')
          ..write('previousId: $previousId, ')
          ..write('action: $action, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('localDay: $localDay, ')
          ..write('title: $title, ')
          ..write('parentPath: $parentPath, ')
          ..write('fromPeriod: $fromPeriod, ')
          ..write('toPeriod: $toPeriod, ')
          ..write('beforeSchedule: $beforeSchedule, ')
          ..write('afterSchedule: $afterSchedule, ')
          ..write('beforeStatus: $beforeStatus, ')
          ..write('afterStatus: $afterStatus, ')
          ..write('operationId: $operationId, ')
          ..write('afterTitle: $afterTitle, ')
          ..write('afterParentPath: $afterParentPath, ')
          ..write('beforeArchivedAt: $beforeArchivedAt, ')
          ..write('afterArchivedAt: $afterArchivedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PlanningBatchesTable extends PlanningBatches
    with TableInfo<$PlanningBatchesTable, PlanningBatchRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlanningBatchesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rootKeyMeta = const VerificationMeta(
    'rootKey',
  );
  @override
  late final GeneratedColumn<String> rootKey = GeneratedColumn<String>(
    'root_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _actionMeta = const VerificationMeta('action');
  @override
  late final GeneratedColumn<String> action = GeneratedColumn<String>(
    'action',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  @override
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _undoOfMeta = const VerificationMeta('undoOf');
  @override
  late final GeneratedColumn<String> undoOf = GeneratedColumn<String>(
    'undo_of',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'UNIQUE REFERENCES planning_batches (id)',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    rootKey,
    action,
    occurredAt,
    undoOf,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'planning_batches';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlanningBatchRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('root_key')) {
      context.handle(
        _rootKeyMeta,
        rootKey.isAcceptableOrUnknown(data['root_key']!, _rootKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_rootKeyMeta);
    }
    if (data.containsKey('action')) {
      context.handle(
        _actionMeta,
        action.isAcceptableOrUnknown(data['action']!, _actionMeta),
      );
    } else if (isInserting) {
      context.missing(_actionMeta);
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('undo_of')) {
      context.handle(
        _undoOfMeta,
        undoOf.isAcceptableOrUnknown(data['undo_of']!, _undoOfMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlanningBatchRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlanningBatchRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      rootKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}root_key'],
      )!,
      action: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}action'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      undoOf: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}undo_of'],
      ),
    );
  }

  @override
  $PlanningBatchesTable createAlias(String alias) {
    return $PlanningBatchesTable(attachedDatabase, alias);
  }
}

class PlanningBatchRow extends DataClass
    implements Insertable<PlanningBatchRow> {
  final String id;
  final String rootKey;
  final String action;
  final int occurredAt;
  final String? undoOf;
  const PlanningBatchRow({
    required this.id,
    required this.rootKey,
    required this.action,
    required this.occurredAt,
    this.undoOf,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['root_key'] = Variable<String>(rootKey);
    map['action'] = Variable<String>(action);
    map['occurred_at'] = Variable<int>(occurredAt);
    if (!nullToAbsent || undoOf != null) {
      map['undo_of'] = Variable<String>(undoOf);
    }
    return map;
  }

  PlanningBatchesCompanion toCompanion(bool nullToAbsent) {
    return PlanningBatchesCompanion(
      id: Value(id),
      rootKey: Value(rootKey),
      action: Value(action),
      occurredAt: Value(occurredAt),
      undoOf: undoOf == null && nullToAbsent
          ? const Value.absent()
          : Value(undoOf),
    );
  }

  factory PlanningBatchRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlanningBatchRow(
      id: serializer.fromJson<String>(json['id']),
      rootKey: serializer.fromJson<String>(json['rootKey']),
      action: serializer.fromJson<String>(json['action']),
      occurredAt: serializer.fromJson<int>(json['occurredAt']),
      undoOf: serializer.fromJson<String?>(json['undoOf']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'rootKey': serializer.toJson<String>(rootKey),
      'action': serializer.toJson<String>(action),
      'occurredAt': serializer.toJson<int>(occurredAt),
      'undoOf': serializer.toJson<String?>(undoOf),
    };
  }

  PlanningBatchRow copyWith({
    String? id,
    String? rootKey,
    String? action,
    int? occurredAt,
    Value<String?> undoOf = const Value.absent(),
  }) => PlanningBatchRow(
    id: id ?? this.id,
    rootKey: rootKey ?? this.rootKey,
    action: action ?? this.action,
    occurredAt: occurredAt ?? this.occurredAt,
    undoOf: undoOf.present ? undoOf.value : this.undoOf,
  );
  PlanningBatchRow copyWithCompanion(PlanningBatchesCompanion data) {
    return PlanningBatchRow(
      id: data.id.present ? data.id.value : this.id,
      rootKey: data.rootKey.present ? data.rootKey.value : this.rootKey,
      action: data.action.present ? data.action.value : this.action,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      undoOf: data.undoOf.present ? data.undoOf.value : this.undoOf,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlanningBatchRow(')
          ..write('id: $id, ')
          ..write('rootKey: $rootKey, ')
          ..write('action: $action, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('undoOf: $undoOf')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, rootKey, action, occurredAt, undoOf);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlanningBatchRow &&
          other.id == this.id &&
          other.rootKey == this.rootKey &&
          other.action == this.action &&
          other.occurredAt == this.occurredAt &&
          other.undoOf == this.undoOf);
}

class PlanningBatchesCompanion extends UpdateCompanion<PlanningBatchRow> {
  final Value<String> id;
  final Value<String> rootKey;
  final Value<String> action;
  final Value<int> occurredAt;
  final Value<String?> undoOf;
  final Value<int> rowid;
  const PlanningBatchesCompanion({
    this.id = const Value.absent(),
    this.rootKey = const Value.absent(),
    this.action = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.undoOf = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PlanningBatchesCompanion.insert({
    required String id,
    required String rootKey,
    required String action,
    required int occurredAt,
    this.undoOf = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       rootKey = Value(rootKey),
       action = Value(action),
       occurredAt = Value(occurredAt);
  static Insertable<PlanningBatchRow> custom({
    Expression<String>? id,
    Expression<String>? rootKey,
    Expression<String>? action,
    Expression<int>? occurredAt,
    Expression<String>? undoOf,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (rootKey != null) 'root_key': rootKey,
      if (action != null) 'action': action,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (undoOf != null) 'undo_of': undoOf,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PlanningBatchesCompanion copyWith({
    Value<String>? id,
    Value<String>? rootKey,
    Value<String>? action,
    Value<int>? occurredAt,
    Value<String?>? undoOf,
    Value<int>? rowid,
  }) {
    return PlanningBatchesCompanion(
      id: id ?? this.id,
      rootKey: rootKey ?? this.rootKey,
      action: action ?? this.action,
      occurredAt: occurredAt ?? this.occurredAt,
      undoOf: undoOf ?? this.undoOf,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (rootKey.present) {
      map['root_key'] = Variable<String>(rootKey.value);
    }
    if (action.present) {
      map['action'] = Variable<String>(action.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<int>(occurredAt.value);
    }
    if (undoOf.present) {
      map['undo_of'] = Variable<String>(undoOf.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlanningBatchesCompanion(')
          ..write('id: $id, ')
          ..write('rootKey: $rootKey, ')
          ..write('action: $action, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('undoOf: $undoOf, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppSettingsEntriesTable extends AppSettingsEntries
    with TableInfo<$AppSettingsEntriesTable, AppSettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppSettingsEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<int> value = GeneratedColumn<int>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppSettingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  AppSettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppSettingRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $AppSettingsEntriesTable createAlias(String alias) {
    return $AppSettingsEntriesTable(attachedDatabase, alias);
  }
}

class AppSettingRow extends DataClass implements Insertable<AppSettingRow> {
  final String key;
  final int value;
  const AppSettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<int>(value);
    return map;
  }

  AppSettingsEntriesCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsEntriesCompanion(key: Value(key), value: Value(value));
  }

  factory AppSettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppSettingRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<int>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<int>(value),
    };
  }

  AppSettingRow copyWith({String? key, int? value}) =>
      AppSettingRow(key: key ?? this.key, value: value ?? this.value);
  AppSettingRow copyWithCompanion(AppSettingsEntriesCompanion data) {
    return AppSettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppSettingRow &&
          other.key == this.key &&
          other.value == this.value);
}

class AppSettingsEntriesCompanion extends UpdateCompanion<AppSettingRow> {
  final Value<String> key;
  final Value<int> value;
  final Value<int> rowid;
  const AppSettingsEntriesCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppSettingsEntriesCompanion.insert({
    required String key,
    required int value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<AppSettingRow> custom({
    Expression<String>? key,
    Expression<int>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppSettingsEntriesCompanion copyWith({
    Value<String>? key,
    Value<int>? value,
    Value<int>? rowid,
  }) {
    return AppSettingsEntriesCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<int>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsEntriesCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncMetaTable extends SyncMeta
    with TableInfo<$SyncMetaTable, SyncMetaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncMetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncMetaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SyncMetaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncMetaRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SyncMetaTable createAlias(String alias) {
    return $SyncMetaTable(attachedDatabase, alias);
  }
}

class SyncMetaRow extends DataClass implements Insertable<SyncMetaRow> {
  final String key;
  final String value;
  const SyncMetaRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SyncMetaCompanion toCompanion(bool nullToAbsent) {
    return SyncMetaCompanion(key: Value(key), value: Value(value));
  }

  factory SyncMetaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncMetaRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  SyncMetaRow copyWith({String? key, String? value}) =>
      SyncMetaRow(key: key ?? this.key, value: value ?? this.value);
  SyncMetaRow copyWithCompanion(SyncMetaCompanion data) {
    return SyncMetaRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncMetaRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncMetaRow &&
          other.key == this.key &&
          other.value == this.value);
}

class SyncMetaCompanion extends UpdateCompanion<SyncMetaRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SyncMetaCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncMetaCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SyncMetaRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncMetaCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SyncMetaCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncMetaCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncOutboxTable extends SyncOutbox
    with TableInfo<$SyncOutboxTable, SyncOutboxRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncOutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  @override
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  @override
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseVersionMeta = const VerificationMeta(
    'baseVersion',
  );
  @override
  late final GeneratedColumn<int> baseVersion = GeneratedColumn<int>(
    'base_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fieldsMeta = const VerificationMeta('fields');
  @override
  late final GeneratedColumn<String> fields = GeneratedColumn<String>(
    'fields',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    revision,
    entityType,
    entityId,
    baseVersion,
    payload,
    fields,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncOutboxRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('base_version')) {
      context.handle(
        _baseVersionMeta,
        baseVersion.isAcceptableOrUnknown(
          data['base_version']!,
          _baseVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baseVersionMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('fields')) {
      context.handle(
        _fieldsMeta,
        fields.isAcceptableOrUnknown(data['fields']!, _fieldsMeta),
      );
    } else if (isInserting) {
      context.missing(_fieldsMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {revision};
  @override
  SyncOutboxRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncOutboxRow(
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      baseVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_version'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      fields: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fields'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $SyncOutboxTable createAlias(String alias) {
    return $SyncOutboxTable(attachedDatabase, alias);
  }
}

class SyncOutboxRow extends DataClass implements Insertable<SyncOutboxRow> {
  final int revision;
  final String entityType;
  final String entityId;
  final int baseVersion;
  final String payload;
  final String fields;
  final int updatedAt;
  const SyncOutboxRow({
    required this.revision,
    required this.entityType,
    required this.entityId,
    required this.baseVersion,
    required this.payload,
    required this.fields,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['revision'] = Variable<int>(revision);
    map['entity_type'] = Variable<String>(entityType);
    map['entity_id'] = Variable<String>(entityId);
    map['base_version'] = Variable<int>(baseVersion);
    map['payload'] = Variable<String>(payload);
    map['fields'] = Variable<String>(fields);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  SyncOutboxCompanion toCompanion(bool nullToAbsent) {
    return SyncOutboxCompanion(
      revision: Value(revision),
      entityType: Value(entityType),
      entityId: Value(entityId),
      baseVersion: Value(baseVersion),
      payload: Value(payload),
      fields: Value(fields),
      updatedAt: Value(updatedAt),
    );
  }

  factory SyncOutboxRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncOutboxRow(
      revision: serializer.fromJson<int>(json['revision']),
      entityType: serializer.fromJson<String>(json['entityType']),
      entityId: serializer.fromJson<String>(json['entityId']),
      baseVersion: serializer.fromJson<int>(json['baseVersion']),
      payload: serializer.fromJson<String>(json['payload']),
      fields: serializer.fromJson<String>(json['fields']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'revision': serializer.toJson<int>(revision),
      'entityType': serializer.toJson<String>(entityType),
      'entityId': serializer.toJson<String>(entityId),
      'baseVersion': serializer.toJson<int>(baseVersion),
      'payload': serializer.toJson<String>(payload),
      'fields': serializer.toJson<String>(fields),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  SyncOutboxRow copyWith({
    int? revision,
    String? entityType,
    String? entityId,
    int? baseVersion,
    String? payload,
    String? fields,
    int? updatedAt,
  }) => SyncOutboxRow(
    revision: revision ?? this.revision,
    entityType: entityType ?? this.entityType,
    entityId: entityId ?? this.entityId,
    baseVersion: baseVersion ?? this.baseVersion,
    payload: payload ?? this.payload,
    fields: fields ?? this.fields,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  SyncOutboxRow copyWithCompanion(SyncOutboxCompanion data) {
    return SyncOutboxRow(
      revision: data.revision.present ? data.revision.value : this.revision,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      baseVersion: data.baseVersion.present
          ? data.baseVersion.value
          : this.baseVersion,
      payload: data.payload.present ? data.payload.value : this.payload,
      fields: data.fields.present ? data.fields.value : this.fields,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxRow(')
          ..write('revision: $revision, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('payload: $payload, ')
          ..write('fields: $fields, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    revision,
    entityType,
    entityId,
    baseVersion,
    payload,
    fields,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncOutboxRow &&
          other.revision == this.revision &&
          other.entityType == this.entityType &&
          other.entityId == this.entityId &&
          other.baseVersion == this.baseVersion &&
          other.payload == this.payload &&
          other.fields == this.fields &&
          other.updatedAt == this.updatedAt);
}

class SyncOutboxCompanion extends UpdateCompanion<SyncOutboxRow> {
  final Value<int> revision;
  final Value<String> entityType;
  final Value<String> entityId;
  final Value<int> baseVersion;
  final Value<String> payload;
  final Value<String> fields;
  final Value<int> updatedAt;
  const SyncOutboxCompanion({
    this.revision = const Value.absent(),
    this.entityType = const Value.absent(),
    this.entityId = const Value.absent(),
    this.baseVersion = const Value.absent(),
    this.payload = const Value.absent(),
    this.fields = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  SyncOutboxCompanion.insert({
    this.revision = const Value.absent(),
    required String entityType,
    required String entityId,
    required int baseVersion,
    required String payload,
    required String fields,
    required int updatedAt,
  }) : entityType = Value(entityType),
       entityId = Value(entityId),
       baseVersion = Value(baseVersion),
       payload = Value(payload),
       fields = Value(fields),
       updatedAt = Value(updatedAt);
  static Insertable<SyncOutboxRow> custom({
    Expression<int>? revision,
    Expression<String>? entityType,
    Expression<String>? entityId,
    Expression<int>? baseVersion,
    Expression<String>? payload,
    Expression<String>? fields,
    Expression<int>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (revision != null) 'revision': revision,
      if (entityType != null) 'entity_type': entityType,
      if (entityId != null) 'entity_id': entityId,
      if (baseVersion != null) 'base_version': baseVersion,
      if (payload != null) 'payload': payload,
      if (fields != null) 'fields': fields,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  SyncOutboxCompanion copyWith({
    Value<int>? revision,
    Value<String>? entityType,
    Value<String>? entityId,
    Value<int>? baseVersion,
    Value<String>? payload,
    Value<String>? fields,
    Value<int>? updatedAt,
  }) {
    return SyncOutboxCompanion(
      revision: revision ?? this.revision,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      baseVersion: baseVersion ?? this.baseVersion,
      payload: payload ?? this.payload,
      fields: fields ?? this.fields,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (baseVersion.present) {
      map['base_version'] = Variable<int>(baseVersion.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (fields.present) {
      map['fields'] = Variable<String>(fields.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxCompanion(')
          ..write('revision: $revision, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('payload: $payload, ')
          ..write('fields: $fields, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $SyncConflictsTable extends SyncConflicts
    with TableInfo<$SyncConflictsTable, SyncConflictRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncConflictsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<String> taskId = GeneratedColumn<String>(
    'task_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fieldNameMeta = const VerificationMeta(
    'fieldName',
  );
  @override
  late final GeneratedColumn<String> fieldName = GeneratedColumn<String>(
    'field_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _localValueMeta = const VerificationMeta(
    'localValue',
  );
  @override
  late final GeneratedColumn<String> localValue = GeneratedColumn<String>(
    'local_value',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _remoteValueMeta = const VerificationMeta(
    'remoteValue',
  );
  @override
  late final GeneratedColumn<String> remoteValue = GeneratedColumn<String>(
    'remote_value',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resolvedAtMeta = const VerificationMeta(
    'resolvedAt',
  );
  @override
  late final GeneratedColumn<int> resolvedAt = GeneratedColumn<int>(
    'resolved_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    taskId,
    fieldName,
    localValue,
    remoteValue,
    createdAt,
    resolvedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_conflicts';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncConflictRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    }
    if (data.containsKey('field_name')) {
      context.handle(
        _fieldNameMeta,
        fieldName.isAcceptableOrUnknown(data['field_name']!, _fieldNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fieldNameMeta);
    }
    if (data.containsKey('local_value')) {
      context.handle(
        _localValueMeta,
        localValue.isAcceptableOrUnknown(data['local_value']!, _localValueMeta),
      );
    }
    if (data.containsKey('remote_value')) {
      context.handle(
        _remoteValueMeta,
        remoteValue.isAcceptableOrUnknown(
          data['remote_value']!,
          _remoteValueMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('resolved_at')) {
      context.handle(
        _resolvedAtMeta,
        resolvedAt.isAcceptableOrUnknown(data['resolved_at']!, _resolvedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SyncConflictRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncConflictRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_id'],
      ),
      fieldName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}field_name'],
      )!,
      localValue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_value'],
      ),
      remoteValue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_value'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      resolvedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}resolved_at'],
      ),
    );
  }

  @override
  $SyncConflictsTable createAlias(String alias) {
    return $SyncConflictsTable(attachedDatabase, alias);
  }
}

class SyncConflictRow extends DataClass implements Insertable<SyncConflictRow> {
  final String id;
  final String? taskId;
  final String fieldName;
  final String? localValue;
  final String? remoteValue;
  final int createdAt;
  final int? resolvedAt;
  const SyncConflictRow({
    required this.id,
    this.taskId,
    required this.fieldName,
    this.localValue,
    this.remoteValue,
    required this.createdAt,
    this.resolvedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || taskId != null) {
      map['task_id'] = Variable<String>(taskId);
    }
    map['field_name'] = Variable<String>(fieldName);
    if (!nullToAbsent || localValue != null) {
      map['local_value'] = Variable<String>(localValue);
    }
    if (!nullToAbsent || remoteValue != null) {
      map['remote_value'] = Variable<String>(remoteValue);
    }
    map['created_at'] = Variable<int>(createdAt);
    if (!nullToAbsent || resolvedAt != null) {
      map['resolved_at'] = Variable<int>(resolvedAt);
    }
    return map;
  }

  SyncConflictsCompanion toCompanion(bool nullToAbsent) {
    return SyncConflictsCompanion(
      id: Value(id),
      taskId: taskId == null && nullToAbsent
          ? const Value.absent()
          : Value(taskId),
      fieldName: Value(fieldName),
      localValue: localValue == null && nullToAbsent
          ? const Value.absent()
          : Value(localValue),
      remoteValue: remoteValue == null && nullToAbsent
          ? const Value.absent()
          : Value(remoteValue),
      createdAt: Value(createdAt),
      resolvedAt: resolvedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(resolvedAt),
    );
  }

  factory SyncConflictRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncConflictRow(
      id: serializer.fromJson<String>(json['id']),
      taskId: serializer.fromJson<String?>(json['taskId']),
      fieldName: serializer.fromJson<String>(json['fieldName']),
      localValue: serializer.fromJson<String?>(json['localValue']),
      remoteValue: serializer.fromJson<String?>(json['remoteValue']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      resolvedAt: serializer.fromJson<int?>(json['resolvedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'taskId': serializer.toJson<String?>(taskId),
      'fieldName': serializer.toJson<String>(fieldName),
      'localValue': serializer.toJson<String?>(localValue),
      'remoteValue': serializer.toJson<String?>(remoteValue),
      'createdAt': serializer.toJson<int>(createdAt),
      'resolvedAt': serializer.toJson<int?>(resolvedAt),
    };
  }

  SyncConflictRow copyWith({
    String? id,
    Value<String?> taskId = const Value.absent(),
    String? fieldName,
    Value<String?> localValue = const Value.absent(),
    Value<String?> remoteValue = const Value.absent(),
    int? createdAt,
    Value<int?> resolvedAt = const Value.absent(),
  }) => SyncConflictRow(
    id: id ?? this.id,
    taskId: taskId.present ? taskId.value : this.taskId,
    fieldName: fieldName ?? this.fieldName,
    localValue: localValue.present ? localValue.value : this.localValue,
    remoteValue: remoteValue.present ? remoteValue.value : this.remoteValue,
    createdAt: createdAt ?? this.createdAt,
    resolvedAt: resolvedAt.present ? resolvedAt.value : this.resolvedAt,
  );
  SyncConflictRow copyWithCompanion(SyncConflictsCompanion data) {
    return SyncConflictRow(
      id: data.id.present ? data.id.value : this.id,
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      fieldName: data.fieldName.present ? data.fieldName.value : this.fieldName,
      localValue: data.localValue.present
          ? data.localValue.value
          : this.localValue,
      remoteValue: data.remoteValue.present
          ? data.remoteValue.value
          : this.remoteValue,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      resolvedAt: data.resolvedAt.present
          ? data.resolvedAt.value
          : this.resolvedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncConflictRow(')
          ..write('id: $id, ')
          ..write('taskId: $taskId, ')
          ..write('fieldName: $fieldName, ')
          ..write('localValue: $localValue, ')
          ..write('remoteValue: $remoteValue, ')
          ..write('createdAt: $createdAt, ')
          ..write('resolvedAt: $resolvedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    taskId,
    fieldName,
    localValue,
    remoteValue,
    createdAt,
    resolvedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncConflictRow &&
          other.id == this.id &&
          other.taskId == this.taskId &&
          other.fieldName == this.fieldName &&
          other.localValue == this.localValue &&
          other.remoteValue == this.remoteValue &&
          other.createdAt == this.createdAt &&
          other.resolvedAt == this.resolvedAt);
}

class SyncConflictsCompanion extends UpdateCompanion<SyncConflictRow> {
  final Value<String> id;
  final Value<String?> taskId;
  final Value<String> fieldName;
  final Value<String?> localValue;
  final Value<String?> remoteValue;
  final Value<int> createdAt;
  final Value<int?> resolvedAt;
  final Value<int> rowid;
  const SyncConflictsCompanion({
    this.id = const Value.absent(),
    this.taskId = const Value.absent(),
    this.fieldName = const Value.absent(),
    this.localValue = const Value.absent(),
    this.remoteValue = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.resolvedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncConflictsCompanion.insert({
    required String id,
    this.taskId = const Value.absent(),
    required String fieldName,
    this.localValue = const Value.absent(),
    this.remoteValue = const Value.absent(),
    required int createdAt,
    this.resolvedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       fieldName = Value(fieldName),
       createdAt = Value(createdAt);
  static Insertable<SyncConflictRow> custom({
    Expression<String>? id,
    Expression<String>? taskId,
    Expression<String>? fieldName,
    Expression<String>? localValue,
    Expression<String>? remoteValue,
    Expression<int>? createdAt,
    Expression<int>? resolvedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (taskId != null) 'task_id': taskId,
      if (fieldName != null) 'field_name': fieldName,
      if (localValue != null) 'local_value': localValue,
      if (remoteValue != null) 'remote_value': remoteValue,
      if (createdAt != null) 'created_at': createdAt,
      if (resolvedAt != null) 'resolved_at': resolvedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncConflictsCompanion copyWith({
    Value<String>? id,
    Value<String?>? taskId,
    Value<String>? fieldName,
    Value<String?>? localValue,
    Value<String?>? remoteValue,
    Value<int>? createdAt,
    Value<int?>? resolvedAt,
    Value<int>? rowid,
  }) {
    return SyncConflictsCompanion(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      fieldName: fieldName ?? this.fieldName,
      localValue: localValue ?? this.localValue,
      remoteValue: remoteValue ?? this.remoteValue,
      createdAt: createdAt ?? this.createdAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (taskId.present) {
      map['task_id'] = Variable<String>(taskId.value);
    }
    if (fieldName.present) {
      map['field_name'] = Variable<String>(fieldName.value);
    }
    if (localValue.present) {
      map['local_value'] = Variable<String>(localValue.value);
    }
    if (remoteValue.present) {
      map['remote_value'] = Variable<String>(remoteValue.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (resolvedAt.present) {
      map['resolved_at'] = Variable<int>(resolvedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncConflictsCompanion(')
          ..write('id: $id, ')
          ..write('taskId: $taskId, ')
          ..write('fieldName: $fieldName, ')
          ..write('localValue: $localValue, ')
          ..write('remoteValue: $remoteValue, ')
          ..write('createdAt: $createdAt, ')
          ..write('resolvedAt: $resolvedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncShadowsTable extends SyncShadows
    with TableInfo<$SyncShadowsTable, SyncShadowRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncShadowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  @override
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  @override
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [entityType, entityId, payload];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_shadows';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncShadowRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {entityType, entityId};
  @override
  SyncShadowRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncShadowRow(
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
    );
  }

  @override
  $SyncShadowsTable createAlias(String alias) {
    return $SyncShadowsTable(attachedDatabase, alias);
  }
}

class SyncShadowRow extends DataClass implements Insertable<SyncShadowRow> {
  final String entityType;
  final String entityId;
  final String payload;
  const SyncShadowRow({
    required this.entityType,
    required this.entityId,
    required this.payload,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['entity_type'] = Variable<String>(entityType);
    map['entity_id'] = Variable<String>(entityId);
    map['payload'] = Variable<String>(payload);
    return map;
  }

  SyncShadowsCompanion toCompanion(bool nullToAbsent) {
    return SyncShadowsCompanion(
      entityType: Value(entityType),
      entityId: Value(entityId),
      payload: Value(payload),
    );
  }

  factory SyncShadowRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncShadowRow(
      entityType: serializer.fromJson<String>(json['entityType']),
      entityId: serializer.fromJson<String>(json['entityId']),
      payload: serializer.fromJson<String>(json['payload']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'entityType': serializer.toJson<String>(entityType),
      'entityId': serializer.toJson<String>(entityId),
      'payload': serializer.toJson<String>(payload),
    };
  }

  SyncShadowRow copyWith({
    String? entityType,
    String? entityId,
    String? payload,
  }) => SyncShadowRow(
    entityType: entityType ?? this.entityType,
    entityId: entityId ?? this.entityId,
    payload: payload ?? this.payload,
  );
  SyncShadowRow copyWithCompanion(SyncShadowsCompanion data) {
    return SyncShadowRow(
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      payload: data.payload.present ? data.payload.value : this.payload,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncShadowRow(')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('payload: $payload')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(entityType, entityId, payload);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncShadowRow &&
          other.entityType == this.entityType &&
          other.entityId == this.entityId &&
          other.payload == this.payload);
}

class SyncShadowsCompanion extends UpdateCompanion<SyncShadowRow> {
  final Value<String> entityType;
  final Value<String> entityId;
  final Value<String> payload;
  final Value<int> rowid;
  const SyncShadowsCompanion({
    this.entityType = const Value.absent(),
    this.entityId = const Value.absent(),
    this.payload = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncShadowsCompanion.insert({
    required String entityType,
    required String entityId,
    required String payload,
    this.rowid = const Value.absent(),
  }) : entityType = Value(entityType),
       entityId = Value(entityId),
       payload = Value(payload);
  static Insertable<SyncShadowRow> custom({
    Expression<String>? entityType,
    Expression<String>? entityId,
    Expression<String>? payload,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (entityType != null) 'entity_type': entityType,
      if (entityId != null) 'entity_id': entityId,
      if (payload != null) 'payload': payload,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncShadowsCompanion copyWith({
    Value<String>? entityType,
    Value<String>? entityId,
    Value<String>? payload,
    Value<int>? rowid,
  }) {
    return SyncShadowsCompanion(
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      payload: payload ?? this.payload,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncShadowsCompanion(')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('payload: $payload, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CanvasBoardsTable extends CanvasBoards
    with TableInfo<$CanvasBoardsTable, CanvasBoardRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CanvasBoardsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _boardKeyMeta = const VerificationMeta(
    'boardKey',
  );
  @override
  late final GeneratedColumn<String> boardKey = GeneratedColumn<String>(
    'board_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _freeMeta = const VerificationMeta('free');
  @override
  late final GeneratedColumn<bool> free = GeneratedColumn<bool>(
    'free',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("free" IN (0, 1))',
    ),
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [boardKey, free, revision];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'canvas_boards';
  @override
  VerificationContext validateIntegrity(
    Insertable<CanvasBoardRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('board_key')) {
      context.handle(
        _boardKeyMeta,
        boardKey.isAcceptableOrUnknown(data['board_key']!, _boardKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_boardKeyMeta);
    }
    if (data.containsKey('free')) {
      context.handle(
        _freeMeta,
        free.isAcceptableOrUnknown(data['free']!, _freeMeta),
      );
    } else if (isInserting) {
      context.missing(_freeMeta);
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    } else if (isInserting) {
      context.missing(_revisionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {boardKey};
  @override
  CanvasBoardRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CanvasBoardRow(
      boardKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}board_key'],
      )!,
      free: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}free'],
      )!,
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  $CanvasBoardsTable createAlias(String alias) {
    return $CanvasBoardsTable(attachedDatabase, alias);
  }
}

class CanvasBoardRow extends DataClass implements Insertable<CanvasBoardRow> {
  final String boardKey;
  final bool free;
  final int revision;
  const CanvasBoardRow({
    required this.boardKey,
    required this.free,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['board_key'] = Variable<String>(boardKey);
    map['free'] = Variable<bool>(free);
    map['revision'] = Variable<int>(revision);
    return map;
  }

  CanvasBoardsCompanion toCompanion(bool nullToAbsent) {
    return CanvasBoardsCompanion(
      boardKey: Value(boardKey),
      free: Value(free),
      revision: Value(revision),
    );
  }

  factory CanvasBoardRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CanvasBoardRow(
      boardKey: serializer.fromJson<String>(json['boardKey']),
      free: serializer.fromJson<bool>(json['free']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'boardKey': serializer.toJson<String>(boardKey),
      'free': serializer.toJson<bool>(free),
      'revision': serializer.toJson<int>(revision),
    };
  }

  CanvasBoardRow copyWith({String? boardKey, bool? free, int? revision}) =>
      CanvasBoardRow(
        boardKey: boardKey ?? this.boardKey,
        free: free ?? this.free,
        revision: revision ?? this.revision,
      );
  CanvasBoardRow copyWithCompanion(CanvasBoardsCompanion data) {
    return CanvasBoardRow(
      boardKey: data.boardKey.present ? data.boardKey.value : this.boardKey,
      free: data.free.present ? data.free.value : this.free,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CanvasBoardRow(')
          ..write('boardKey: $boardKey, ')
          ..write('free: $free, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(boardKey, free, revision);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CanvasBoardRow &&
          other.boardKey == this.boardKey &&
          other.free == this.free &&
          other.revision == this.revision);
}

class CanvasBoardsCompanion extends UpdateCompanion<CanvasBoardRow> {
  final Value<String> boardKey;
  final Value<bool> free;
  final Value<int> revision;
  final Value<int> rowid;
  const CanvasBoardsCompanion({
    this.boardKey = const Value.absent(),
    this.free = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CanvasBoardsCompanion.insert({
    required String boardKey,
    required bool free,
    required int revision,
    this.rowid = const Value.absent(),
  }) : boardKey = Value(boardKey),
       free = Value(free),
       revision = Value(revision);
  static Insertable<CanvasBoardRow> custom({
    Expression<String>? boardKey,
    Expression<bool>? free,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (boardKey != null) 'board_key': boardKey,
      if (free != null) 'free': free,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CanvasBoardsCompanion copyWith({
    Value<String>? boardKey,
    Value<bool>? free,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return CanvasBoardsCompanion(
      boardKey: boardKey ?? this.boardKey,
      free: free ?? this.free,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (boardKey.present) {
      map['board_key'] = Variable<String>(boardKey.value);
    }
    if (free.present) {
      map['free'] = Variable<bool>(free.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CanvasBoardsCompanion(')
          ..write('boardKey: $boardKey, ')
          ..write('free: $free, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CanvasPositionsTable extends CanvasPositions
    with TableInfo<$CanvasPositionsTable, CanvasPositionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CanvasPositionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _boardKeyMeta = const VerificationMeta(
    'boardKey',
  );
  @override
  late final GeneratedColumn<String> boardKey = GeneratedColumn<String>(
    'board_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES canvas_boards (board_key)',
    ),
  );
  static const VerificationMeta _nodeIdMeta = const VerificationMeta('nodeId');
  @override
  late final GeneratedColumn<String> nodeId = GeneratedColumn<String>(
    'node_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _xMeta = const VerificationMeta('x');
  @override
  late final GeneratedColumn<double> x = GeneratedColumn<double>(
    'x',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _yMeta = const VerificationMeta('y');
  @override
  late final GeneratedColumn<double> y = GeneratedColumn<double>(
    'y',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lockedMeta = const VerificationMeta('locked');
  @override
  late final GeneratedColumn<bool> locked = GeneratedColumn<bool>(
    'locked',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("locked" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [boardKey, nodeId, x, y, locked];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'canvas_positions';
  @override
  VerificationContext validateIntegrity(
    Insertable<CanvasPositionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('board_key')) {
      context.handle(
        _boardKeyMeta,
        boardKey.isAcceptableOrUnknown(data['board_key']!, _boardKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_boardKeyMeta);
    }
    if (data.containsKey('node_id')) {
      context.handle(
        _nodeIdMeta,
        nodeId.isAcceptableOrUnknown(data['node_id']!, _nodeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_nodeIdMeta);
    }
    if (data.containsKey('x')) {
      context.handle(_xMeta, x.isAcceptableOrUnknown(data['x']!, _xMeta));
    } else if (isInserting) {
      context.missing(_xMeta);
    }
    if (data.containsKey('y')) {
      context.handle(_yMeta, y.isAcceptableOrUnknown(data['y']!, _yMeta));
    } else if (isInserting) {
      context.missing(_yMeta);
    }
    if (data.containsKey('locked')) {
      context.handle(
        _lockedMeta,
        locked.isAcceptableOrUnknown(data['locked']!, _lockedMeta),
      );
    } else if (isInserting) {
      context.missing(_lockedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {boardKey, nodeId};
  @override
  CanvasPositionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CanvasPositionRow(
      boardKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}board_key'],
      )!,
      nodeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}node_id'],
      )!,
      x: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}x'],
      )!,
      y: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}y'],
      )!,
      locked: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}locked'],
      )!,
    );
  }

  @override
  $CanvasPositionsTable createAlias(String alias) {
    return $CanvasPositionsTable(attachedDatabase, alias);
  }
}

class CanvasPositionRow extends DataClass
    implements Insertable<CanvasPositionRow> {
  final String boardKey;
  final String nodeId;
  final double x;
  final double y;
  final bool locked;
  const CanvasPositionRow({
    required this.boardKey,
    required this.nodeId,
    required this.x,
    required this.y,
    required this.locked,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['board_key'] = Variable<String>(boardKey);
    map['node_id'] = Variable<String>(nodeId);
    map['x'] = Variable<double>(x);
    map['y'] = Variable<double>(y);
    map['locked'] = Variable<bool>(locked);
    return map;
  }

  CanvasPositionsCompanion toCompanion(bool nullToAbsent) {
    return CanvasPositionsCompanion(
      boardKey: Value(boardKey),
      nodeId: Value(nodeId),
      x: Value(x),
      y: Value(y),
      locked: Value(locked),
    );
  }

  factory CanvasPositionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CanvasPositionRow(
      boardKey: serializer.fromJson<String>(json['boardKey']),
      nodeId: serializer.fromJson<String>(json['nodeId']),
      x: serializer.fromJson<double>(json['x']),
      y: serializer.fromJson<double>(json['y']),
      locked: serializer.fromJson<bool>(json['locked']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'boardKey': serializer.toJson<String>(boardKey),
      'nodeId': serializer.toJson<String>(nodeId),
      'x': serializer.toJson<double>(x),
      'y': serializer.toJson<double>(y),
      'locked': serializer.toJson<bool>(locked),
    };
  }

  CanvasPositionRow copyWith({
    String? boardKey,
    String? nodeId,
    double? x,
    double? y,
    bool? locked,
  }) => CanvasPositionRow(
    boardKey: boardKey ?? this.boardKey,
    nodeId: nodeId ?? this.nodeId,
    x: x ?? this.x,
    y: y ?? this.y,
    locked: locked ?? this.locked,
  );
  CanvasPositionRow copyWithCompanion(CanvasPositionsCompanion data) {
    return CanvasPositionRow(
      boardKey: data.boardKey.present ? data.boardKey.value : this.boardKey,
      nodeId: data.nodeId.present ? data.nodeId.value : this.nodeId,
      x: data.x.present ? data.x.value : this.x,
      y: data.y.present ? data.y.value : this.y,
      locked: data.locked.present ? data.locked.value : this.locked,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CanvasPositionRow(')
          ..write('boardKey: $boardKey, ')
          ..write('nodeId: $nodeId, ')
          ..write('x: $x, ')
          ..write('y: $y, ')
          ..write('locked: $locked')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(boardKey, nodeId, x, y, locked);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CanvasPositionRow &&
          other.boardKey == this.boardKey &&
          other.nodeId == this.nodeId &&
          other.x == this.x &&
          other.y == this.y &&
          other.locked == this.locked);
}

class CanvasPositionsCompanion extends UpdateCompanion<CanvasPositionRow> {
  final Value<String> boardKey;
  final Value<String> nodeId;
  final Value<double> x;
  final Value<double> y;
  final Value<bool> locked;
  final Value<int> rowid;
  const CanvasPositionsCompanion({
    this.boardKey = const Value.absent(),
    this.nodeId = const Value.absent(),
    this.x = const Value.absent(),
    this.y = const Value.absent(),
    this.locked = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CanvasPositionsCompanion.insert({
    required String boardKey,
    required String nodeId,
    required double x,
    required double y,
    required bool locked,
    this.rowid = const Value.absent(),
  }) : boardKey = Value(boardKey),
       nodeId = Value(nodeId),
       x = Value(x),
       y = Value(y),
       locked = Value(locked);
  static Insertable<CanvasPositionRow> custom({
    Expression<String>? boardKey,
    Expression<String>? nodeId,
    Expression<double>? x,
    Expression<double>? y,
    Expression<bool>? locked,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (boardKey != null) 'board_key': boardKey,
      if (nodeId != null) 'node_id': nodeId,
      if (x != null) 'x': x,
      if (y != null) 'y': y,
      if (locked != null) 'locked': locked,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CanvasPositionsCompanion copyWith({
    Value<String>? boardKey,
    Value<String>? nodeId,
    Value<double>? x,
    Value<double>? y,
    Value<bool>? locked,
    Value<int>? rowid,
  }) {
    return CanvasPositionsCompanion(
      boardKey: boardKey ?? this.boardKey,
      nodeId: nodeId ?? this.nodeId,
      x: x ?? this.x,
      y: y ?? this.y,
      locked: locked ?? this.locked,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (boardKey.present) {
      map['board_key'] = Variable<String>(boardKey.value);
    }
    if (nodeId.present) {
      map['node_id'] = Variable<String>(nodeId.value);
    }
    if (x.present) {
      map['x'] = Variable<double>(x.value);
    }
    if (y.present) {
      map['y'] = Variable<double>(y.value);
    }
    if (locked.present) {
      map['locked'] = Variable<bool>(locked.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CanvasPositionsCompanion(')
          ..write('boardKey: $boardKey, ')
          ..write('nodeId: $nodeId, ')
          ..write('x: $x, ')
          ..write('y: $y, ')
          ..write('locked: $locked, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $LongTermGoalsTable longTermGoals = $LongTermGoalsTable(this);
  late final $TasksTable tasks = $TasksTable(this);
  late final $PlanEventsTable planEvents = $PlanEventsTable(this);
  late final $PlanningBatchesTable planningBatches = $PlanningBatchesTable(
    this,
  );
  late final $AppSettingsEntriesTable appSettingsEntries =
      $AppSettingsEntriesTable(this);
  late final $SyncMetaTable syncMeta = $SyncMetaTable(this);
  late final $SyncOutboxTable syncOutbox = $SyncOutboxTable(this);
  late final $SyncConflictsTable syncConflicts = $SyncConflictsTable(this);
  late final $SyncShadowsTable syncShadows = $SyncShadowsTable(this);
  late final $CanvasBoardsTable canvasBoards = $CanvasBoardsTable(this);
  late final $CanvasPositionsTable canvasPositions = $CanvasPositionsTable(
    this,
  );
  late final Index idxTasksGranularityPeriod = Index(
    'idx_tasks_granularity_period',
    'CREATE INDEX idx_tasks_granularity_period ON tasks (deleted_at, granularity, period_key, sort_order)',
  );
  late final Index idxTasksParentId = Index(
    'idx_tasks_parent_id',
    'CREATE INDEX idx_tasks_parent_id ON tasks (parent_id)',
  );
  late final Index idxTasksGoalId = Index(
    'idx_tasks_goal_id',
    'CREATE INDEX idx_tasks_goal_id ON tasks (goal_id)',
  );
  late final Index idxTasksReminderScan = Index(
    'idx_tasks_reminder_scan',
    'CREATE INDEX idx_tasks_reminder_scan ON tasks (deleted_at, granularity, status, notified_at, period_key)',
  );
  late final Index idxPlanEventsTask = Index(
    'idx_plan_events_task',
    'CREATE INDEX idx_plan_events_task ON plan_events (task_id, occurred_at, id)',
  );
  late final Index idxPlanEventsPeriod = Index(
    'idx_plan_events_period',
    'CREATE INDEX idx_plan_events_period ON plan_events (from_period, task_id)',
  );
  late final Index idxPlanEventsOperation = Index(
    'idx_plan_events_operation',
    'CREATE UNIQUE INDEX idx_plan_events_operation ON plan_events (operation_id, task_id)',
  );
  late final Index idxSyncOutboxEntity = Index(
    'idx_sync_outbox_entity',
    'CREATE INDEX idx_sync_outbox_entity ON sync_outbox (entity_type, entity_id, revision)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    longTermGoals,
    tasks,
    planEvents,
    planningBatches,
    appSettingsEntries,
    syncMeta,
    syncOutbox,
    syncConflicts,
    syncShadows,
    canvasBoards,
    canvasPositions,
    idxTasksGranularityPeriod,
    idxTasksParentId,
    idxTasksGoalId,
    idxTasksReminderScan,
    idxPlanEventsTask,
    idxPlanEventsPeriod,
    idxPlanEventsOperation,
    idxSyncOutboxEntity,
  ];
}

typedef $$LongTermGoalsTableCreateCompanionBuilder =
    LongTermGoalsCompanion Function({
      required String id,
      required String title,
      Value<String?> note,
      Value<String?> colorKey,
      Value<double> sortOrder,
      Value<int> status,
      required int createdAt,
      required int updatedAt,
      Value<int?> completedAt,
      Value<int?> archivedAt,
      Value<int?> deletedAt,
      Value<int> rowid,
    });
typedef $$LongTermGoalsTableUpdateCompanionBuilder =
    LongTermGoalsCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<String?> note,
      Value<String?> colorKey,
      Value<double> sortOrder,
      Value<int> status,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> completedAt,
      Value<int?> archivedAt,
      Value<int?> deletedAt,
      Value<int> rowid,
    });

final class $$LongTermGoalsTableReferences
    extends
        BaseReferences<_$AppDatabase, $LongTermGoalsTable, LongTermGoalRow> {
  $$LongTermGoalsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$TasksTable, List<TaskRow>> _tasksRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.tasks,
    aliasName: 'long_term_goals__id__tasks__goal_id',
  );

  $$TasksTableProcessedTableManager get tasksRefs {
    final manager = $$TasksTableTableManager(
      $_db,
      $_db.tasks,
    ).filter((f) => f.goalId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_tasksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$LongTermGoalsTableFilterComposer
    extends Composer<_$AppDatabase, $LongTermGoalsTable> {
  $$LongTermGoalsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> tasksRefs(
    Expression<bool> Function($$TasksTableFilterComposer f) f,
  ) {
    final $$TasksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.goalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableFilterComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LongTermGoalsTableOrderingComposer
    extends Composer<_$AppDatabase, $LongTermGoalsTable> {
  $$LongTermGoalsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LongTermGoalsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LongTermGoalsTable> {
  $$LongTermGoalsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get colorKey =>
      $composableBuilder(column: $table.colorKey, builder: (column) => column);

  GeneratedColumn<double> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  Expression<T> tasksRefs<T extends Object>(
    Expression<T> Function($$TasksTableAnnotationComposer a) f,
  ) {
    final $$TasksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.goalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableAnnotationComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LongTermGoalsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LongTermGoalsTable,
          LongTermGoalRow,
          $$LongTermGoalsTableFilterComposer,
          $$LongTermGoalsTableOrderingComposer,
          $$LongTermGoalsTableAnnotationComposer,
          $$LongTermGoalsTableCreateCompanionBuilder,
          $$LongTermGoalsTableUpdateCompanionBuilder,
          (LongTermGoalRow, $$LongTermGoalsTableReferences),
          LongTermGoalRow,
          PrefetchHooks Function({bool tasksRefs})
        > {
  $$LongTermGoalsTableTableManager(_$AppDatabase db, $LongTermGoalsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LongTermGoalsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LongTermGoalsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LongTermGoalsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> colorKey = const Value.absent(),
                Value<double> sortOrder = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> completedAt = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LongTermGoalsCompanion(
                id: id,
                title: title,
                note: note,
                colorKey: colorKey,
                sortOrder: sortOrder,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                completedAt: completedAt,
                archivedAt: archivedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                Value<String?> note = const Value.absent(),
                Value<String?> colorKey = const Value.absent(),
                Value<double> sortOrder = const Value.absent(),
                Value<int> status = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> completedAt = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LongTermGoalsCompanion.insert(
                id: id,
                title: title,
                note: note,
                colorKey: colorKey,
                sortOrder: sortOrder,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                completedAt: completedAt,
                archivedAt: archivedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LongTermGoalsTable, LongTermGoalRow>(table),
                  $$LongTermGoalsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({tasksRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (tasksRefs) db.tasks],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (tasksRefs)
                    await $_getPrefetchedDataByColumns<
                      LongTermGoalRow,
                      $LongTermGoalsTable,
                      TaskRow,
                      $TasksTable
                    >(
                      currentTable: table,
                      referencedTable: $$LongTermGoalsTableReferences
                          ._tasksRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$LongTermGoalsTableReferences(
                            db,
                            table,
                            p0,
                          ).tasksRefs,
                      currentColumn: 'id',
                      referencedColumn: 'goal_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$LongTermGoalsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LongTermGoalsTable,
      LongTermGoalRow,
      $$LongTermGoalsTableFilterComposer,
      $$LongTermGoalsTableOrderingComposer,
      $$LongTermGoalsTableAnnotationComposer,
      $$LongTermGoalsTableCreateCompanionBuilder,
      $$LongTermGoalsTableUpdateCompanionBuilder,
      (LongTermGoalRow, $$LongTermGoalsTableReferences),
      LongTermGoalRow,
      PrefetchHooks Function({bool tasksRefs})
    >;
typedef $$TasksTableCreateCompanionBuilder = TasksCompanion Function({
  required String id,
  required String title,
  Value<String?> note,
  Value<String?> parentId,
  required int granularity,
  required String periodKey,
  required String originalPeriodKey,
  Value<int> deferCount,
  Value<int?> startMinute,
  Value<int?> endMinute,
  Value<int?> remindOffsetMinutes,
  Value<int?> notifiedAt,
  Value<int> status,
  Value<double> sortOrder,
  required int createdAt,
  required int updatedAt,
  Value<int?> completedAt,
  Value<int?> deletedAt,
  Value<int> serverVersion,
  Value<int> syncDirty,
  Value<String?> lastModifiedBy,
  Value<String?> colorKey,
  Value<String?> goalId,
  Value<String?> planRevisionId,
  Value<int?> archivedAt,
  Value<int> rowid,
});
typedef $$TasksTableUpdateCompanionBuilder = TasksCompanion Function({
  Value<String> id,
  Value<String> title,
  Value<String?> note,
  Value<String?> parentId,
  Value<int> granularity,
  Value<String> periodKey,
  Value<String> originalPeriodKey,
  Value<int> deferCount,
  Value<int?> startMinute,
  Value<int?> endMinute,
  Value<int?> remindOffsetMinutes,
  Value<int?> notifiedAt,
  Value<int> status,
  Value<double> sortOrder,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> completedAt,
  Value<int?> deletedAt,
  Value<int> serverVersion,
  Value<int> syncDirty,
  Value<String?> lastModifiedBy,
  Value<String?> colorKey,
  Value<String?> goalId,
  Value<String?> planRevisionId,
  Value<int?> archivedAt,
  Value<int> rowid,
});

final class $$TasksTableReferences
    extends BaseReferences<_$AppDatabase, $TasksTable, TaskRow> {
  $$TasksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $TasksTable _parentIdTable(_$AppDatabase db) =>
      db.tasks.createAlias('tasks__parent_id__tasks__id');

  $$TasksTableProcessedTableManager? get parentId {
    final $_column = $_itemColumn<String>('parent_id');
    if ($_column == null) return null;
    final manager = $$TasksTableTableManager(
      $_db,
      $_db.tasks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_parentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $LongTermGoalsTable _goalIdTable(_$AppDatabase db) =>
      db.longTermGoals.createAlias('tasks__goal_id__long_term_goals__id');

  $$LongTermGoalsTableProcessedTableManager? get goalId {
    final $_column = $_itemColumn<String>('goal_id');
    if ($_column == null) return null;
    final manager = $$LongTermGoalsTableTableManager(
      $_db,
      $_db.longTermGoals,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_goalIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$PlanEventsTable, List<PlanEventRow>>
  _planEventsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.planEvents,
    aliasName: 'tasks__id__plan_events__task_id',
  );

  $$PlanEventsTableProcessedTableManager get planEventsRefs {
    final manager = $$PlanEventsTableTableManager(
      $_db,
      $_db.planEvents,
    ).filter((f) => f.taskId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_planEventsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TasksTableFilterComposer extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get granularity => $composableBuilder(
    column: $table.granularity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get periodKey => $composableBuilder(
    column: $table.periodKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalPeriodKey => $composableBuilder(
    column: $table.originalPeriodKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deferCount => $composableBuilder(
    column: $table.deferCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startMinute => $composableBuilder(
    column: $table.startMinute,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endMinute => $composableBuilder(
    column: $table.endMinute,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get remindOffsetMinutes => $composableBuilder(
    column: $table.remindOffsetMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get notifiedAt => $composableBuilder(
    column: $table.notifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncDirty => $composableBuilder(
    column: $table.syncDirty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastModifiedBy => $composableBuilder(
    column: $table.lastModifiedBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get planRevisionId => $composableBuilder(
    column: $table.planRevisionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$TasksTableFilterComposer get parentId {
    final $$TasksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableFilterComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LongTermGoalsTableFilterComposer get goalId {
    final $$LongTermGoalsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.goalId,
      referencedTable: $db.longTermGoals,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LongTermGoalsTableFilterComposer(
            $db: $db,
            $table: $db.longTermGoals,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> planEventsRefs(
    Expression<bool> Function($$PlanEventsTableFilterComposer f) f,
  ) {
    final $$PlanEventsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.planEvents,
      getReferencedColumn: (t) => t.taskId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlanEventsTableFilterComposer(
            $db: $db,
            $table: $db.planEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TasksTableOrderingComposer
    extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get granularity => $composableBuilder(
    column: $table.granularity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get periodKey => $composableBuilder(
    column: $table.periodKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalPeriodKey => $composableBuilder(
    column: $table.originalPeriodKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deferCount => $composableBuilder(
    column: $table.deferCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startMinute => $composableBuilder(
    column: $table.startMinute,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endMinute => $composableBuilder(
    column: $table.endMinute,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get remindOffsetMinutes => $composableBuilder(
    column: $table.remindOffsetMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get notifiedAt => $composableBuilder(
    column: $table.notifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncDirty => $composableBuilder(
    column: $table.syncDirty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastModifiedBy => $composableBuilder(
    column: $table.lastModifiedBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get planRevisionId => $composableBuilder(
    column: $table.planRevisionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$TasksTableOrderingComposer get parentId {
    final $$TasksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableOrderingComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LongTermGoalsTableOrderingComposer get goalId {
    final $$LongTermGoalsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.goalId,
      referencedTable: $db.longTermGoals,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LongTermGoalsTableOrderingComposer(
            $db: $db,
            $table: $db.longTermGoals,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TasksTableAnnotationComposer
    extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get granularity => $composableBuilder(
    column: $table.granularity,
    builder: (column) => column,
  );

  GeneratedColumn<String> get periodKey =>
      $composableBuilder(column: $table.periodKey, builder: (column) => column);

  GeneratedColumn<String> get originalPeriodKey => $composableBuilder(
    column: $table.originalPeriodKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get deferCount => $composableBuilder(
    column: $table.deferCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startMinute => $composableBuilder(
    column: $table.startMinute,
    builder: (column) => column,
  );

  GeneratedColumn<int> get endMinute =>
      $composableBuilder(column: $table.endMinute, builder: (column) => column);

  GeneratedColumn<int> get remindOffsetMinutes => $composableBuilder(
    column: $table.remindOffsetMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get notifiedAt => $composableBuilder(
    column: $table.notifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<double> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get syncDirty =>
      $composableBuilder(column: $table.syncDirty, builder: (column) => column);

  GeneratedColumn<String> get lastModifiedBy => $composableBuilder(
    column: $table.lastModifiedBy,
    builder: (column) => column,
  );

  GeneratedColumn<String> get colorKey =>
      $composableBuilder(column: $table.colorKey, builder: (column) => column);

  GeneratedColumn<String> get planRevisionId => $composableBuilder(
    column: $table.planRevisionId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  $$TasksTableAnnotationComposer get parentId {
    final $$TasksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableAnnotationComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LongTermGoalsTableAnnotationComposer get goalId {
    final $$LongTermGoalsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.goalId,
      referencedTable: $db.longTermGoals,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LongTermGoalsTableAnnotationComposer(
            $db: $db,
            $table: $db.longTermGoals,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> planEventsRefs<T extends Object>(
    Expression<T> Function($$PlanEventsTableAnnotationComposer a) f,
  ) {
    final $$PlanEventsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.planEvents,
      getReferencedColumn: (t) => t.taskId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlanEventsTableAnnotationComposer(
            $db: $db,
            $table: $db.planEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TasksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TasksTable,
          TaskRow,
          $$TasksTableFilterComposer,
          $$TasksTableOrderingComposer,
          $$TasksTableAnnotationComposer,
          $$TasksTableCreateCompanionBuilder,
          $$TasksTableUpdateCompanionBuilder,
          (TaskRow, $$TasksTableReferences),
          TaskRow,
          PrefetchHooks Function({
            bool parentId,
            bool goalId,
            bool planEventsRefs,
          })
        > {
  $$TasksTableTableManager(_$AppDatabase db, $TasksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                Value<int> granularity = const Value.absent(),
                Value<String> periodKey = const Value.absent(),
                Value<String> originalPeriodKey = const Value.absent(),
                Value<int> deferCount = const Value.absent(),
                Value<int?> startMinute = const Value.absent(),
                Value<int?> endMinute = const Value.absent(),
                Value<int?> remindOffsetMinutes = const Value.absent(),
                Value<int?> notifiedAt = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<double> sortOrder = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> completedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> serverVersion = const Value.absent(),
                Value<int> syncDirty = const Value.absent(),
                Value<String?> lastModifiedBy = const Value.absent(),
                Value<String?> colorKey = const Value.absent(),
                Value<String?> goalId = const Value.absent(),
                Value<String?> planRevisionId = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TasksCompanion(
                id: id,
                title: title,
                note: note,
                parentId: parentId,
                granularity: granularity,
                periodKey: periodKey,
                originalPeriodKey: originalPeriodKey,
                deferCount: deferCount,
                startMinute: startMinute,
                endMinute: endMinute,
                remindOffsetMinutes: remindOffsetMinutes,
                notifiedAt: notifiedAt,
                status: status,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                completedAt: completedAt,
                deletedAt: deletedAt,
                serverVersion: serverVersion,
                syncDirty: syncDirty,
                lastModifiedBy: lastModifiedBy,
                colorKey: colorKey,
                goalId: goalId,
                planRevisionId: planRevisionId,
                archivedAt: archivedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                Value<String?> note = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                required int granularity,
                required String periodKey,
                required String originalPeriodKey,
                Value<int> deferCount = const Value.absent(),
                Value<int?> startMinute = const Value.absent(),
                Value<int?> endMinute = const Value.absent(),
                Value<int?> remindOffsetMinutes = const Value.absent(),
                Value<int?> notifiedAt = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<double> sortOrder = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> completedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> serverVersion = const Value.absent(),
                Value<int> syncDirty = const Value.absent(),
                Value<String?> lastModifiedBy = const Value.absent(),
                Value<String?> colorKey = const Value.absent(),
                Value<String?> goalId = const Value.absent(),
                Value<String?> planRevisionId = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TasksCompanion.insert(
                id: id,
                title: title,
                note: note,
                parentId: parentId,
                granularity: granularity,
                periodKey: periodKey,
                originalPeriodKey: originalPeriodKey,
                deferCount: deferCount,
                startMinute: startMinute,
                endMinute: endMinute,
                remindOffsetMinutes: remindOffsetMinutes,
                notifiedAt: notifiedAt,
                status: status,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                completedAt: completedAt,
                deletedAt: deletedAt,
                serverVersion: serverVersion,
                syncDirty: syncDirty,
                lastModifiedBy: lastModifiedBy,
                colorKey: colorKey,
                goalId: goalId,
                planRevisionId: planRevisionId,
                archivedAt: archivedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TasksTable, TaskRow>(table),
                  $$TasksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({parentId = false, goalId = false, planEventsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [if (planEventsRefs) db.planEvents],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (parentId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.parentId,
                            referencedTable: $$TasksTableReferences
                                ._parentIdTable(db),
                            referencedColumn: $$TasksTableReferences
                                ._parentIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (goalId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.goalId,
                            referencedTable: $$TasksTableReferences
                                ._goalIdTable(db),
                            referencedColumn: $$TasksTableReferences
                                ._goalIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (planEventsRefs)
                        await $_getPrefetchedDataByColumns<
                          TaskRow,
                          $TasksTable,
                          PlanEventRow,
                          $PlanEventsTable
                        >(
                          currentTable: table,
                          referencedTable: $$TasksTableReferences
                              ._planEventsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TasksTableReferences(
                                db,
                                table,
                                p0,
                              ).planEventsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'task_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$TasksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TasksTable,
      TaskRow,
      $$TasksTableFilterComposer,
      $$TasksTableOrderingComposer,
      $$TasksTableAnnotationComposer,
      $$TasksTableCreateCompanionBuilder,
      $$TasksTableUpdateCompanionBuilder,
      (TaskRow, $$TasksTableReferences),
      TaskRow,
      PrefetchHooks Function({bool parentId, bool goalId, bool planEventsRefs})
    >;
typedef $$PlanEventsTableCreateCompanionBuilder = PlanEventsCompanion Function({
  required String id,
  required String taskId,
  Value<String?> previousId,
  required String action,
  required int occurredAt,
  required String localDay,
  required String title,
  required String parentPath,
  required String fromPeriod,
  required String toPeriod,
  required String beforeSchedule,
  required String afterSchedule,
  required int beforeStatus,
  required int afterStatus,
  Value<String?> operationId,
  Value<String?> afterTitle,
  Value<String?> afterParentPath,
  Value<int?> beforeArchivedAt,
  Value<int?> afterArchivedAt,
  Value<int> rowid,
});
typedef $$PlanEventsTableUpdateCompanionBuilder = PlanEventsCompanion Function({
  Value<String> id,
  Value<String> taskId,
  Value<String?> previousId,
  Value<String> action,
  Value<int> occurredAt,
  Value<String> localDay,
  Value<String> title,
  Value<String> parentPath,
  Value<String> fromPeriod,
  Value<String> toPeriod,
  Value<String> beforeSchedule,
  Value<String> afterSchedule,
  Value<int> beforeStatus,
  Value<int> afterStatus,
  Value<String?> operationId,
  Value<String?> afterTitle,
  Value<String?> afterParentPath,
  Value<int?> beforeArchivedAt,
  Value<int?> afterArchivedAt,
  Value<int> rowid,
});

final class $$PlanEventsTableReferences
    extends BaseReferences<_$AppDatabase, $PlanEventsTable, PlanEventRow> {
  $$PlanEventsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $TasksTable _taskIdTable(_$AppDatabase db) =>
      db.tasks.createAlias('plan_events__task_id__tasks__id');

  $$TasksTableProcessedTableManager get taskId {
    final $_column = $_itemColumn<String>('task_id')!;

    final manager = $$TasksTableTableManager(
      $_db,
      $_db.tasks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_taskIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PlanEventsTable _previousIdTable(_$AppDatabase db) =>
      db.planEvents.createAlias('plan_events__previous_id__plan_events__id');

  $$PlanEventsTableProcessedTableManager? get previousId {
    final $_column = $_itemColumn<String>('previous_id');
    if ($_column == null) return null;
    final manager = $$PlanEventsTableTableManager(
      $_db,
      $_db.planEvents,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_previousIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PlanEventsTableFilterComposer
    extends Composer<_$AppDatabase, $PlanEventsTable> {
  $$PlanEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get action => $composableBuilder(
    column: $table.action,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localDay => $composableBuilder(
    column: $table.localDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentPath => $composableBuilder(
    column: $table.parentPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fromPeriod => $composableBuilder(
    column: $table.fromPeriod,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toPeriod => $composableBuilder(
    column: $table.toPeriod,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get beforeSchedule => $composableBuilder(
    column: $table.beforeSchedule,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get afterSchedule => $composableBuilder(
    column: $table.afterSchedule,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get beforeStatus => $composableBuilder(
    column: $table.beforeStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get afterStatus => $composableBuilder(
    column: $table.afterStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get afterTitle => $composableBuilder(
    column: $table.afterTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get afterParentPath => $composableBuilder(
    column: $table.afterParentPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get beforeArchivedAt => $composableBuilder(
    column: $table.beforeArchivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get afterArchivedAt => $composableBuilder(
    column: $table.afterArchivedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$TasksTableFilterComposer get taskId {
    final $$TasksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableFilterComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlanEventsTableFilterComposer get previousId {
    final $$PlanEventsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.previousId,
      referencedTable: $db.planEvents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlanEventsTableFilterComposer(
            $db: $db,
            $table: $db.planEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlanEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $PlanEventsTable> {
  $$PlanEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get action => $composableBuilder(
    column: $table.action,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localDay => $composableBuilder(
    column: $table.localDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentPath => $composableBuilder(
    column: $table.parentPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fromPeriod => $composableBuilder(
    column: $table.fromPeriod,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toPeriod => $composableBuilder(
    column: $table.toPeriod,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get beforeSchedule => $composableBuilder(
    column: $table.beforeSchedule,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get afterSchedule => $composableBuilder(
    column: $table.afterSchedule,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get beforeStatus => $composableBuilder(
    column: $table.beforeStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get afterStatus => $composableBuilder(
    column: $table.afterStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get afterTitle => $composableBuilder(
    column: $table.afterTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get afterParentPath => $composableBuilder(
    column: $table.afterParentPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get beforeArchivedAt => $composableBuilder(
    column: $table.beforeArchivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get afterArchivedAt => $composableBuilder(
    column: $table.afterArchivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$TasksTableOrderingComposer get taskId {
    final $$TasksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableOrderingComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlanEventsTableOrderingComposer get previousId {
    final $$PlanEventsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.previousId,
      referencedTable: $db.planEvents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlanEventsTableOrderingComposer(
            $db: $db,
            $table: $db.planEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlanEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PlanEventsTable> {
  $$PlanEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => column);

  GeneratedColumn<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localDay =>
      $composableBuilder(column: $table.localDay, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get parentPath => $composableBuilder(
    column: $table.parentPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fromPeriod => $composableBuilder(
    column: $table.fromPeriod,
    builder: (column) => column,
  );

  GeneratedColumn<String> get toPeriod =>
      $composableBuilder(column: $table.toPeriod, builder: (column) => column);

  GeneratedColumn<String> get beforeSchedule => $composableBuilder(
    column: $table.beforeSchedule,
    builder: (column) => column,
  );

  GeneratedColumn<String> get afterSchedule => $composableBuilder(
    column: $table.afterSchedule,
    builder: (column) => column,
  );

  GeneratedColumn<int> get beforeStatus => $composableBuilder(
    column: $table.beforeStatus,
    builder: (column) => column,
  );

  GeneratedColumn<int> get afterStatus => $composableBuilder(
    column: $table.afterStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get afterTitle => $composableBuilder(
    column: $table.afterTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get afterParentPath => $composableBuilder(
    column: $table.afterParentPath,
    builder: (column) => column,
  );

  GeneratedColumn<int> get beforeArchivedAt => $composableBuilder(
    column: $table.beforeArchivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get afterArchivedAt => $composableBuilder(
    column: $table.afterArchivedAt,
    builder: (column) => column,
  );

  $$TasksTableAnnotationComposer get taskId {
    final $$TasksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableAnnotationComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlanEventsTableAnnotationComposer get previousId {
    final $$PlanEventsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.previousId,
      referencedTable: $db.planEvents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlanEventsTableAnnotationComposer(
            $db: $db,
            $table: $db.planEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlanEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PlanEventsTable,
          PlanEventRow,
          $$PlanEventsTableFilterComposer,
          $$PlanEventsTableOrderingComposer,
          $$PlanEventsTableAnnotationComposer,
          $$PlanEventsTableCreateCompanionBuilder,
          $$PlanEventsTableUpdateCompanionBuilder,
          (PlanEventRow, $$PlanEventsTableReferences),
          PlanEventRow,
          PrefetchHooks Function({bool taskId, bool previousId})
        > {
  $$PlanEventsTableTableManager(_$AppDatabase db, $PlanEventsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlanEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlanEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlanEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> taskId = const Value.absent(),
                Value<String?> previousId = const Value.absent(),
                Value<String> action = const Value.absent(),
                Value<int> occurredAt = const Value.absent(),
                Value<String> localDay = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> parentPath = const Value.absent(),
                Value<String> fromPeriod = const Value.absent(),
                Value<String> toPeriod = const Value.absent(),
                Value<String> beforeSchedule = const Value.absent(),
                Value<String> afterSchedule = const Value.absent(),
                Value<int> beforeStatus = const Value.absent(),
                Value<int> afterStatus = const Value.absent(),
                Value<String?> operationId = const Value.absent(),
                Value<String?> afterTitle = const Value.absent(),
                Value<String?> afterParentPath = const Value.absent(),
                Value<int?> beforeArchivedAt = const Value.absent(),
                Value<int?> afterArchivedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlanEventsCompanion(
                id: id,
                taskId: taskId,
                previousId: previousId,
                action: action,
                occurredAt: occurredAt,
                localDay: localDay,
                title: title,
                parentPath: parentPath,
                fromPeriod: fromPeriod,
                toPeriod: toPeriod,
                beforeSchedule: beforeSchedule,
                afterSchedule: afterSchedule,
                beforeStatus: beforeStatus,
                afterStatus: afterStatus,
                operationId: operationId,
                afterTitle: afterTitle,
                afterParentPath: afterParentPath,
                beforeArchivedAt: beforeArchivedAt,
                afterArchivedAt: afterArchivedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String taskId,
                Value<String?> previousId = const Value.absent(),
                required String action,
                required int occurredAt,
                required String localDay,
                required String title,
                required String parentPath,
                required String fromPeriod,
                required String toPeriod,
                required String beforeSchedule,
                required String afterSchedule,
                required int beforeStatus,
                required int afterStatus,
                Value<String?> operationId = const Value.absent(),
                Value<String?> afterTitle = const Value.absent(),
                Value<String?> afterParentPath = const Value.absent(),
                Value<int?> beforeArchivedAt = const Value.absent(),
                Value<int?> afterArchivedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlanEventsCompanion.insert(
                id: id,
                taskId: taskId,
                previousId: previousId,
                action: action,
                occurredAt: occurredAt,
                localDay: localDay,
                title: title,
                parentPath: parentPath,
                fromPeriod: fromPeriod,
                toPeriod: toPeriod,
                beforeSchedule: beforeSchedule,
                afterSchedule: afterSchedule,
                beforeStatus: beforeStatus,
                afterStatus: afterStatus,
                operationId: operationId,
                afterTitle: afterTitle,
                afterParentPath: afterParentPath,
                beforeArchivedAt: beforeArchivedAt,
                afterArchivedAt: afterArchivedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PlanEventsTable, PlanEventRow>(table),
                  $$PlanEventsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({taskId = false, previousId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (taskId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.taskId,
                        referencedTable: $$PlanEventsTableReferences
                            ._taskIdTable(db),
                        referencedColumn: $$PlanEventsTableReferences
                            ._taskIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (previousId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.previousId,
                        referencedTable: $$PlanEventsTableReferences
                            ._previousIdTable(db),
                        referencedColumn: $$PlanEventsTableReferences
                            ._previousIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PlanEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PlanEventsTable,
      PlanEventRow,
      $$PlanEventsTableFilterComposer,
      $$PlanEventsTableOrderingComposer,
      $$PlanEventsTableAnnotationComposer,
      $$PlanEventsTableCreateCompanionBuilder,
      $$PlanEventsTableUpdateCompanionBuilder,
      (PlanEventRow, $$PlanEventsTableReferences),
      PlanEventRow,
      PrefetchHooks Function({bool taskId, bool previousId})
    >;
typedef $$PlanningBatchesTableCreateCompanionBuilder =
    PlanningBatchesCompanion Function({
      required String id,
      required String rootKey,
      required String action,
      required int occurredAt,
      Value<String?> undoOf,
      Value<int> rowid,
    });
typedef $$PlanningBatchesTableUpdateCompanionBuilder =
    PlanningBatchesCompanion Function({
      Value<String> id,
      Value<String> rootKey,
      Value<String> action,
      Value<int> occurredAt,
      Value<String?> undoOf,
      Value<int> rowid,
    });

final class $$PlanningBatchesTableReferences
    extends
        BaseReferences<_$AppDatabase, $PlanningBatchesTable, PlanningBatchRow> {
  $$PlanningBatchesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $PlanningBatchesTable _undoOfTable(_$AppDatabase db) => db
      .planningBatches
      .createAlias('planning_batches__undo_of__planning_batches__id');

  $$PlanningBatchesTableProcessedTableManager? get undoOf {
    final $_column = $_itemColumn<String>('undo_of');
    if ($_column == null) return null;
    final manager = $$PlanningBatchesTableTableManager(
      $_db,
      $_db.planningBatches,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_undoOfTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PlanningBatchesTableFilterComposer
    extends Composer<_$AppDatabase, $PlanningBatchesTable> {
  $$PlanningBatchesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rootKey => $composableBuilder(
    column: $table.rootKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get action => $composableBuilder(
    column: $table.action,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  $$PlanningBatchesTableFilterComposer get undoOf {
    final $$PlanningBatchesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.undoOf,
      referencedTable: $db.planningBatches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlanningBatchesTableFilterComposer(
            $db: $db,
            $table: $db.planningBatches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlanningBatchesTableOrderingComposer
    extends Composer<_$AppDatabase, $PlanningBatchesTable> {
  $$PlanningBatchesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rootKey => $composableBuilder(
    column: $table.rootKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get action => $composableBuilder(
    column: $table.action,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$PlanningBatchesTableOrderingComposer get undoOf {
    final $$PlanningBatchesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.undoOf,
      referencedTable: $db.planningBatches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlanningBatchesTableOrderingComposer(
            $db: $db,
            $table: $db.planningBatches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlanningBatchesTableAnnotationComposer
    extends Composer<_$AppDatabase, $PlanningBatchesTable> {
  $$PlanningBatchesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get rootKey =>
      $composableBuilder(column: $table.rootKey, builder: (column) => column);

  GeneratedColumn<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => column);

  GeneratedColumn<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  $$PlanningBatchesTableAnnotationComposer get undoOf {
    final $$PlanningBatchesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.undoOf,
      referencedTable: $db.planningBatches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlanningBatchesTableAnnotationComposer(
            $db: $db,
            $table: $db.planningBatches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlanningBatchesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PlanningBatchesTable,
          PlanningBatchRow,
          $$PlanningBatchesTableFilterComposer,
          $$PlanningBatchesTableOrderingComposer,
          $$PlanningBatchesTableAnnotationComposer,
          $$PlanningBatchesTableCreateCompanionBuilder,
          $$PlanningBatchesTableUpdateCompanionBuilder,
          (PlanningBatchRow, $$PlanningBatchesTableReferences),
          PlanningBatchRow,
          PrefetchHooks Function({bool undoOf})
        > {
  $$PlanningBatchesTableTableManager(
    _$AppDatabase db,
    $PlanningBatchesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlanningBatchesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlanningBatchesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlanningBatchesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> rootKey = const Value.absent(),
                Value<String> action = const Value.absent(),
                Value<int> occurredAt = const Value.absent(),
                Value<String?> undoOf = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlanningBatchesCompanion(
                id: id,
                rootKey: rootKey,
                action: action,
                occurredAt: occurredAt,
                undoOf: undoOf,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String rootKey,
                required String action,
                required int occurredAt,
                Value<String?> undoOf = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlanningBatchesCompanion.insert(
                id: id,
                rootKey: rootKey,
                action: action,
                occurredAt: occurredAt,
                undoOf: undoOf,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PlanningBatchesTable, PlanningBatchRow>(table),
                  $$PlanningBatchesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({undoOf = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (undoOf) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.undoOf,
                        referencedTable: $$PlanningBatchesTableReferences
                            ._undoOfTable(db),
                        referencedColumn: $$PlanningBatchesTableReferences
                            ._undoOfTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PlanningBatchesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PlanningBatchesTable,
      PlanningBatchRow,
      $$PlanningBatchesTableFilterComposer,
      $$PlanningBatchesTableOrderingComposer,
      $$PlanningBatchesTableAnnotationComposer,
      $$PlanningBatchesTableCreateCompanionBuilder,
      $$PlanningBatchesTableUpdateCompanionBuilder,
      (PlanningBatchRow, $$PlanningBatchesTableReferences),
      PlanningBatchRow,
      PrefetchHooks Function({bool undoOf})
    >;
typedef $$AppSettingsEntriesTableCreateCompanionBuilder =
    AppSettingsEntriesCompanion Function({
      required String key,
      required int value,
      Value<int> rowid,
    });
typedef $$AppSettingsEntriesTableUpdateCompanionBuilder =
    AppSettingsEntriesCompanion Function({
      Value<String> key,
      Value<int> value,
      Value<int> rowid,
    });

class $$AppSettingsEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $AppSettingsEntriesTable> {
  $$AppSettingsEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppSettingsEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $AppSettingsEntriesTable> {
  $$AppSettingsEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppSettingsEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppSettingsEntriesTable> {
  $$AppSettingsEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<int> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$AppSettingsEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppSettingsEntriesTable,
          AppSettingRow,
          $$AppSettingsEntriesTableFilterComposer,
          $$AppSettingsEntriesTableOrderingComposer,
          $$AppSettingsEntriesTableAnnotationComposer,
          $$AppSettingsEntriesTableCreateCompanionBuilder,
          $$AppSettingsEntriesTableUpdateCompanionBuilder,
          (
            AppSettingRow,
            BaseReferences<
              _$AppDatabase,
              $AppSettingsEntriesTable,
              AppSettingRow
            >,
          ),
          AppSettingRow,
          PrefetchHooks Function()
        > {
  $$AppSettingsEntriesTableTableManager(
    _$AppDatabase db,
    $AppSettingsEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppSettingsEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppSettingsEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppSettingsEntriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<int> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsEntriesCompanion(
                key: key,
                value: value,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required int value,
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsEntriesCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppSettingsEntriesTable, AppSettingRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AppSettingsEntriesTable,
                    AppSettingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppSettingsEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppSettingsEntriesTable,
      AppSettingRow,
      $$AppSettingsEntriesTableFilterComposer,
      $$AppSettingsEntriesTableOrderingComposer,
      $$AppSettingsEntriesTableAnnotationComposer,
      $$AppSettingsEntriesTableCreateCompanionBuilder,
      $$AppSettingsEntriesTableUpdateCompanionBuilder,
      (
        AppSettingRow,
        BaseReferences<_$AppDatabase, $AppSettingsEntriesTable, AppSettingRow>,
      ),
      AppSettingRow,
      PrefetchHooks Function()
    >;
typedef $$SyncMetaTableCreateCompanionBuilder = SyncMetaCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$SyncMetaTableUpdateCompanionBuilder = SyncMetaCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$SyncMetaTableFilterComposer
    extends Composer<_$AppDatabase, $SyncMetaTable> {
  $$SyncMetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncMetaTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncMetaTable> {
  $$SyncMetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncMetaTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncMetaTable> {
  $$SyncMetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SyncMetaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncMetaTable,
          SyncMetaRow,
          $$SyncMetaTableFilterComposer,
          $$SyncMetaTableOrderingComposer,
          $$SyncMetaTableAnnotationComposer,
          $$SyncMetaTableCreateCompanionBuilder,
          $$SyncMetaTableUpdateCompanionBuilder,
          (
            SyncMetaRow,
            BaseReferences<_$AppDatabase, $SyncMetaTable, SyncMetaRow>,
          ),
          SyncMetaRow,
          PrefetchHooks Function()
        > {
  $$SyncMetaTableTableManager(_$AppDatabase db, $SyncMetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncMetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncMetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncMetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SyncMetaCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => SyncMetaCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncMetaTable, SyncMetaRow>(table),
                  BaseReferences<_$AppDatabase, $SyncMetaTable, SyncMetaRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncMetaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncMetaTable,
      SyncMetaRow,
      $$SyncMetaTableFilterComposer,
      $$SyncMetaTableOrderingComposer,
      $$SyncMetaTableAnnotationComposer,
      $$SyncMetaTableCreateCompanionBuilder,
      $$SyncMetaTableUpdateCompanionBuilder,
      (SyncMetaRow, BaseReferences<_$AppDatabase, $SyncMetaTable, SyncMetaRow>),
      SyncMetaRow,
      PrefetchHooks Function()
    >;
typedef $$SyncOutboxTableCreateCompanionBuilder = SyncOutboxCompanion Function({
  Value<int> revision,
  required String entityType,
  required String entityId,
  required int baseVersion,
  required String payload,
  required String fields,
  required int updatedAt,
});
typedef $$SyncOutboxTableUpdateCompanionBuilder = SyncOutboxCompanion Function({
  Value<int> revision,
  Value<String> entityType,
  Value<String> entityId,
  Value<int> baseVersion,
  Value<String> payload,
  Value<String> fields,
  Value<int> updatedAt,
});

class $$SyncOutboxTableFilterComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fields => $composableBuilder(
    column: $table.fields,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncOutboxTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fields => $composableBuilder(
    column: $table.fields,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncOutboxTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<String> get fields =>
      $composableBuilder(column: $table.fields, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$SyncOutboxTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncOutboxTable,
          SyncOutboxRow,
          $$SyncOutboxTableFilterComposer,
          $$SyncOutboxTableOrderingComposer,
          $$SyncOutboxTableAnnotationComposer,
          $$SyncOutboxTableCreateCompanionBuilder,
          $$SyncOutboxTableUpdateCompanionBuilder,
          (
            SyncOutboxRow,
            BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxRow>,
          ),
          SyncOutboxRow,
          PrefetchHooks Function()
        > {
  $$SyncOutboxTableTableManager(_$AppDatabase db, $SyncOutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncOutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncOutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncOutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> revision = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<int> baseVersion = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<String> fields = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
              }) => SyncOutboxCompanion(
                revision: revision,
                entityType: entityType,
                entityId: entityId,
                baseVersion: baseVersion,
                payload: payload,
                fields: fields,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> revision = const Value.absent(),
                required String entityType,
                required String entityId,
                required int baseVersion,
                required String payload,
                required String fields,
                required int updatedAt,
              }) => SyncOutboxCompanion.insert(
                revision: revision,
                entityType: entityType,
                entityId: entityId,
                baseVersion: baseVersion,
                payload: payload,
                fields: fields,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncOutboxTable, SyncOutboxRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SyncOutboxTable,
                    SyncOutboxRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncOutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncOutboxTable,
      SyncOutboxRow,
      $$SyncOutboxTableFilterComposer,
      $$SyncOutboxTableOrderingComposer,
      $$SyncOutboxTableAnnotationComposer,
      $$SyncOutboxTableCreateCompanionBuilder,
      $$SyncOutboxTableUpdateCompanionBuilder,
      (
        SyncOutboxRow,
        BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxRow>,
      ),
      SyncOutboxRow,
      PrefetchHooks Function()
    >;
typedef $$SyncConflictsTableCreateCompanionBuilder =
    SyncConflictsCompanion Function({
      required String id,
      Value<String?> taskId,
      required String fieldName,
      Value<String?> localValue,
      Value<String?> remoteValue,
      required int createdAt,
      Value<int?> resolvedAt,
      Value<int> rowid,
    });
typedef $$SyncConflictsTableUpdateCompanionBuilder =
    SyncConflictsCompanion Function({
      Value<String> id,
      Value<String?> taskId,
      Value<String> fieldName,
      Value<String?> localValue,
      Value<String?> remoteValue,
      Value<int> createdAt,
      Value<int?> resolvedAt,
      Value<int> rowid,
    });

class $$SyncConflictsTableFilterComposer
    extends Composer<_$AppDatabase, $SyncConflictsTable> {
  $$SyncConflictsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fieldName => $composableBuilder(
    column: $table.fieldName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localValue => $composableBuilder(
    column: $table.localValue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remoteValue => $composableBuilder(
    column: $table.remoteValue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncConflictsTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncConflictsTable> {
  $$SyncConflictsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fieldName => $composableBuilder(
    column: $table.fieldName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localValue => $composableBuilder(
    column: $table.localValue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remoteValue => $composableBuilder(
    column: $table.remoteValue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncConflictsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncConflictsTable> {
  $$SyncConflictsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get taskId =>
      $composableBuilder(column: $table.taskId, builder: (column) => column);

  GeneratedColumn<String> get fieldName =>
      $composableBuilder(column: $table.fieldName, builder: (column) => column);

  GeneratedColumn<String> get localValue => $composableBuilder(
    column: $table.localValue,
    builder: (column) => column,
  );

  GeneratedColumn<String> get remoteValue => $composableBuilder(
    column: $table.remoteValue,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => column,
  );
}

class $$SyncConflictsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncConflictsTable,
          SyncConflictRow,
          $$SyncConflictsTableFilterComposer,
          $$SyncConflictsTableOrderingComposer,
          $$SyncConflictsTableAnnotationComposer,
          $$SyncConflictsTableCreateCompanionBuilder,
          $$SyncConflictsTableUpdateCompanionBuilder,
          (
            SyncConflictRow,
            BaseReferences<_$AppDatabase, $SyncConflictsTable, SyncConflictRow>,
          ),
          SyncConflictRow,
          PrefetchHooks Function()
        > {
  $$SyncConflictsTableTableManager(_$AppDatabase db, $SyncConflictsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncConflictsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncConflictsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncConflictsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> taskId = const Value.absent(),
                Value<String> fieldName = const Value.absent(),
                Value<String?> localValue = const Value.absent(),
                Value<String?> remoteValue = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int?> resolvedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncConflictsCompanion(
                id: id,
                taskId: taskId,
                fieldName: fieldName,
                localValue: localValue,
                remoteValue: remoteValue,
                createdAt: createdAt,
                resolvedAt: resolvedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> taskId = const Value.absent(),
                required String fieldName,
                Value<String?> localValue = const Value.absent(),
                Value<String?> remoteValue = const Value.absent(),
                required int createdAt,
                Value<int?> resolvedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncConflictsCompanion.insert(
                id: id,
                taskId: taskId,
                fieldName: fieldName,
                localValue: localValue,
                remoteValue: remoteValue,
                createdAt: createdAt,
                resolvedAt: resolvedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncConflictsTable, SyncConflictRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SyncConflictsTable,
                    SyncConflictRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncConflictsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncConflictsTable,
      SyncConflictRow,
      $$SyncConflictsTableFilterComposer,
      $$SyncConflictsTableOrderingComposer,
      $$SyncConflictsTableAnnotationComposer,
      $$SyncConflictsTableCreateCompanionBuilder,
      $$SyncConflictsTableUpdateCompanionBuilder,
      (
        SyncConflictRow,
        BaseReferences<_$AppDatabase, $SyncConflictsTable, SyncConflictRow>,
      ),
      SyncConflictRow,
      PrefetchHooks Function()
    >;
typedef $$SyncShadowsTableCreateCompanionBuilder =
    SyncShadowsCompanion Function({
      required String entityType,
      required String entityId,
      required String payload,
      Value<int> rowid,
    });
typedef $$SyncShadowsTableUpdateCompanionBuilder =
    SyncShadowsCompanion Function({
      Value<String> entityType,
      Value<String> entityId,
      Value<String> payload,
      Value<int> rowid,
    });

class $$SyncShadowsTableFilterComposer
    extends Composer<_$AppDatabase, $SyncShadowsTable> {
  $$SyncShadowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncShadowsTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncShadowsTable> {
  $$SyncShadowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncShadowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncShadowsTable> {
  $$SyncShadowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);
}

class $$SyncShadowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncShadowsTable,
          SyncShadowRow,
          $$SyncShadowsTableFilterComposer,
          $$SyncShadowsTableOrderingComposer,
          $$SyncShadowsTableAnnotationComposer,
          $$SyncShadowsTableCreateCompanionBuilder,
          $$SyncShadowsTableUpdateCompanionBuilder,
          (
            SyncShadowRow,
            BaseReferences<_$AppDatabase, $SyncShadowsTable, SyncShadowRow>,
          ),
          SyncShadowRow,
          PrefetchHooks Function()
        > {
  $$SyncShadowsTableTableManager(_$AppDatabase db, $SyncShadowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncShadowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncShadowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncShadowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> entityType = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncShadowsCompanion(
                entityType: entityType,
                entityId: entityId,
                payload: payload,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String entityType,
                required String entityId,
                required String payload,
                Value<int> rowid = const Value.absent(),
              }) => SyncShadowsCompanion.insert(
                entityType: entityType,
                entityId: entityId,
                payload: payload,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncShadowsTable, SyncShadowRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SyncShadowsTable,
                    SyncShadowRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncShadowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncShadowsTable,
      SyncShadowRow,
      $$SyncShadowsTableFilterComposer,
      $$SyncShadowsTableOrderingComposer,
      $$SyncShadowsTableAnnotationComposer,
      $$SyncShadowsTableCreateCompanionBuilder,
      $$SyncShadowsTableUpdateCompanionBuilder,
      (
        SyncShadowRow,
        BaseReferences<_$AppDatabase, $SyncShadowsTable, SyncShadowRow>,
      ),
      SyncShadowRow,
      PrefetchHooks Function()
    >;
typedef $$CanvasBoardsTableCreateCompanionBuilder =
    CanvasBoardsCompanion Function({
      required String boardKey,
      required bool free,
      required int revision,
      Value<int> rowid,
    });
typedef $$CanvasBoardsTableUpdateCompanionBuilder =
    CanvasBoardsCompanion Function({
      Value<String> boardKey,
      Value<bool> free,
      Value<int> revision,
      Value<int> rowid,
    });

final class $$CanvasBoardsTableReferences
    extends BaseReferences<_$AppDatabase, $CanvasBoardsTable, CanvasBoardRow> {
  $$CanvasBoardsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$CanvasPositionsTable, List<CanvasPositionRow>>
  _canvasPositionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.canvasPositions,
    aliasName: 'canvas_boards__board_key__canvas_positions__board_key',
  );

  $$CanvasPositionsTableProcessedTableManager get canvasPositionsRefs {
    final manager =
        $$CanvasPositionsTableTableManager($_db, $_db.canvasPositions).filter(
          (f) =>
              f.boardKey.boardKey.sqlEquals($_itemColumn<String>('board_key')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _canvasPositionsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CanvasBoardsTableFilterComposer
    extends Composer<_$AppDatabase, $CanvasBoardsTable> {
  $$CanvasBoardsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get boardKey => $composableBuilder(
    column: $table.boardKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get free => $composableBuilder(
    column: $table.free,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> canvasPositionsRefs(
    Expression<bool> Function($$CanvasPositionsTableFilterComposer f) f,
  ) {
    final $$CanvasPositionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.boardKey,
      referencedTable: $db.canvasPositions,
      getReferencedColumn: (t) => t.boardKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CanvasPositionsTableFilterComposer(
            $db: $db,
            $table: $db.canvasPositions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CanvasBoardsTableOrderingComposer
    extends Composer<_$AppDatabase, $CanvasBoardsTable> {
  $$CanvasBoardsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get boardKey => $composableBuilder(
    column: $table.boardKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get free => $composableBuilder(
    column: $table.free,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CanvasBoardsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CanvasBoardsTable> {
  $$CanvasBoardsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get boardKey =>
      $composableBuilder(column: $table.boardKey, builder: (column) => column);

  GeneratedColumn<bool> get free =>
      $composableBuilder(column: $table.free, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  Expression<T> canvasPositionsRefs<T extends Object>(
    Expression<T> Function($$CanvasPositionsTableAnnotationComposer a) f,
  ) {
    final $$CanvasPositionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.boardKey,
      referencedTable: $db.canvasPositions,
      getReferencedColumn: (t) => t.boardKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CanvasPositionsTableAnnotationComposer(
            $db: $db,
            $table: $db.canvasPositions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CanvasBoardsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CanvasBoardsTable,
          CanvasBoardRow,
          $$CanvasBoardsTableFilterComposer,
          $$CanvasBoardsTableOrderingComposer,
          $$CanvasBoardsTableAnnotationComposer,
          $$CanvasBoardsTableCreateCompanionBuilder,
          $$CanvasBoardsTableUpdateCompanionBuilder,
          (CanvasBoardRow, $$CanvasBoardsTableReferences),
          CanvasBoardRow,
          PrefetchHooks Function({bool canvasPositionsRefs})
        > {
  $$CanvasBoardsTableTableManager(_$AppDatabase db, $CanvasBoardsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CanvasBoardsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CanvasBoardsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CanvasBoardsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> boardKey = const Value.absent(),
                Value<bool> free = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CanvasBoardsCompanion(
                boardKey: boardKey,
                free: free,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String boardKey,
                required bool free,
                required int revision,
                Value<int> rowid = const Value.absent(),
              }) => CanvasBoardsCompanion.insert(
                boardKey: boardKey,
                free: free,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CanvasBoardsTable, CanvasBoardRow>(table),
                  $$CanvasBoardsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({canvasPositionsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (canvasPositionsRefs) db.canvasPositions,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (canvasPositionsRefs)
                    await $_getPrefetchedDataByColumns<
                      CanvasBoardRow,
                      $CanvasBoardsTable,
                      CanvasPositionRow,
                      $CanvasPositionsTable
                    >(
                      currentTable: table,
                      referencedTable: $$CanvasBoardsTableReferences
                          ._canvasPositionsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$CanvasBoardsTableReferences(
                            db,
                            table,
                            p0,
                          ).canvasPositionsRefs,
                      currentColumn: 'board_key',
                      referencedColumn: 'board_key',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$CanvasBoardsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CanvasBoardsTable,
      CanvasBoardRow,
      $$CanvasBoardsTableFilterComposer,
      $$CanvasBoardsTableOrderingComposer,
      $$CanvasBoardsTableAnnotationComposer,
      $$CanvasBoardsTableCreateCompanionBuilder,
      $$CanvasBoardsTableUpdateCompanionBuilder,
      (CanvasBoardRow, $$CanvasBoardsTableReferences),
      CanvasBoardRow,
      PrefetchHooks Function({bool canvasPositionsRefs})
    >;
typedef $$CanvasPositionsTableCreateCompanionBuilder =
    CanvasPositionsCompanion Function({
      required String boardKey,
      required String nodeId,
      required double x,
      required double y,
      required bool locked,
      Value<int> rowid,
    });
typedef $$CanvasPositionsTableUpdateCompanionBuilder =
    CanvasPositionsCompanion Function({
      Value<String> boardKey,
      Value<String> nodeId,
      Value<double> x,
      Value<double> y,
      Value<bool> locked,
      Value<int> rowid,
    });

final class $$CanvasPositionsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $CanvasPositionsTable,
          CanvasPositionRow
        > {
  $$CanvasPositionsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $CanvasBoardsTable _boardKeyTable(_$AppDatabase db) => db.canvasBoards
      .createAlias('canvas_positions__board_key__canvas_boards__board_key');

  $$CanvasBoardsTableProcessedTableManager get boardKey {
    final $_column = $_itemColumn<String>('board_key')!;

    final manager = $$CanvasBoardsTableTableManager(
      $_db,
      $_db.canvasBoards,
    ).filter((f) => f.boardKey.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_boardKeyTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$CanvasPositionsTableFilterComposer
    extends Composer<_$AppDatabase, $CanvasPositionsTable> {
  $$CanvasPositionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get nodeId => $composableBuilder(
    column: $table.nodeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get x => $composableBuilder(
    column: $table.x,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get y => $composableBuilder(
    column: $table.y,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get locked => $composableBuilder(
    column: $table.locked,
    builder: (column) => ColumnFilters(column),
  );

  $$CanvasBoardsTableFilterComposer get boardKey {
    final $$CanvasBoardsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.boardKey,
      referencedTable: $db.canvasBoards,
      getReferencedColumn: (t) => t.boardKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CanvasBoardsTableFilterComposer(
            $db: $db,
            $table: $db.canvasBoards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CanvasPositionsTableOrderingComposer
    extends Composer<_$AppDatabase, $CanvasPositionsTable> {
  $$CanvasPositionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get nodeId => $composableBuilder(
    column: $table.nodeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get x => $composableBuilder(
    column: $table.x,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get y => $composableBuilder(
    column: $table.y,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get locked => $composableBuilder(
    column: $table.locked,
    builder: (column) => ColumnOrderings(column),
  );

  $$CanvasBoardsTableOrderingComposer get boardKey {
    final $$CanvasBoardsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.boardKey,
      referencedTable: $db.canvasBoards,
      getReferencedColumn: (t) => t.boardKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CanvasBoardsTableOrderingComposer(
            $db: $db,
            $table: $db.canvasBoards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CanvasPositionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CanvasPositionsTable> {
  $$CanvasPositionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get nodeId =>
      $composableBuilder(column: $table.nodeId, builder: (column) => column);

  GeneratedColumn<double> get x =>
      $composableBuilder(column: $table.x, builder: (column) => column);

  GeneratedColumn<double> get y =>
      $composableBuilder(column: $table.y, builder: (column) => column);

  GeneratedColumn<bool> get locked =>
      $composableBuilder(column: $table.locked, builder: (column) => column);

  $$CanvasBoardsTableAnnotationComposer get boardKey {
    final $$CanvasBoardsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.boardKey,
      referencedTable: $db.canvasBoards,
      getReferencedColumn: (t) => t.boardKey,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CanvasBoardsTableAnnotationComposer(
            $db: $db,
            $table: $db.canvasBoards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CanvasPositionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CanvasPositionsTable,
          CanvasPositionRow,
          $$CanvasPositionsTableFilterComposer,
          $$CanvasPositionsTableOrderingComposer,
          $$CanvasPositionsTableAnnotationComposer,
          $$CanvasPositionsTableCreateCompanionBuilder,
          $$CanvasPositionsTableUpdateCompanionBuilder,
          (CanvasPositionRow, $$CanvasPositionsTableReferences),
          CanvasPositionRow,
          PrefetchHooks Function({bool boardKey})
        > {
  $$CanvasPositionsTableTableManager(
    _$AppDatabase db,
    $CanvasPositionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CanvasPositionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CanvasPositionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CanvasPositionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> boardKey = const Value.absent(),
                Value<String> nodeId = const Value.absent(),
                Value<double> x = const Value.absent(),
                Value<double> y = const Value.absent(),
                Value<bool> locked = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CanvasPositionsCompanion(
                boardKey: boardKey,
                nodeId: nodeId,
                x: x,
                y: y,
                locked: locked,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String boardKey,
                required String nodeId,
                required double x,
                required double y,
                required bool locked,
                Value<int> rowid = const Value.absent(),
              }) => CanvasPositionsCompanion.insert(
                boardKey: boardKey,
                nodeId: nodeId,
                x: x,
                y: y,
                locked: locked,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CanvasPositionsTable, CanvasPositionRow>(table),
                  $$CanvasPositionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({boardKey = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (boardKey) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.boardKey,
                        referencedTable: $$CanvasPositionsTableReferences
                            ._boardKeyTable(db),
                        referencedColumn: $$CanvasPositionsTableReferences
                            ._boardKeyTable(db)
                            .boardKey,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$CanvasPositionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CanvasPositionsTable,
      CanvasPositionRow,
      $$CanvasPositionsTableFilterComposer,
      $$CanvasPositionsTableOrderingComposer,
      $$CanvasPositionsTableAnnotationComposer,
      $$CanvasPositionsTableCreateCompanionBuilder,
      $$CanvasPositionsTableUpdateCompanionBuilder,
      (CanvasPositionRow, $$CanvasPositionsTableReferences),
      CanvasPositionRow,
      PrefetchHooks Function({bool boardKey})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$LongTermGoalsTableTableManager get longTermGoals =>
      $$LongTermGoalsTableTableManager(_db, _db.longTermGoals);
  $$TasksTableTableManager get tasks =>
      $$TasksTableTableManager(_db, _db.tasks);
  $$PlanEventsTableTableManager get planEvents =>
      $$PlanEventsTableTableManager(_db, _db.planEvents);
  $$PlanningBatchesTableTableManager get planningBatches =>
      $$PlanningBatchesTableTableManager(_db, _db.planningBatches);
  $$AppSettingsEntriesTableTableManager get appSettingsEntries =>
      $$AppSettingsEntriesTableTableManager(_db, _db.appSettingsEntries);
  $$SyncMetaTableTableManager get syncMeta =>
      $$SyncMetaTableTableManager(_db, _db.syncMeta);
  $$SyncOutboxTableTableManager get syncOutbox =>
      $$SyncOutboxTableTableManager(_db, _db.syncOutbox);
  $$SyncConflictsTableTableManager get syncConflicts =>
      $$SyncConflictsTableTableManager(_db, _db.syncConflicts);
  $$SyncShadowsTableTableManager get syncShadows =>
      $$SyncShadowsTableTableManager(_db, _db.syncShadows);
  $$CanvasBoardsTableTableManager get canvasBoards =>
      $$CanvasBoardsTableTableManager(_db, _db.canvasBoards);
  $$CanvasPositionsTableTableManager get canvasPositions =>
      $$CanvasPositionsTableTableManager(_db, _db.canvasPositions);
}
