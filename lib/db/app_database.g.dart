// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $TaskItemsTable extends TaskItems
    with TableInfo<$TaskItemsTable, TaskItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<Kind, String> kind =
      GeneratedColumn<String>(
        'kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<Kind>($TaskItemsTable.$converterkind);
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
  static const VerificationMeta _parentIDMeta = const VerificationMeta(
    'parentID',
  );
  @override
  late final GeneratedColumn<String> parentID = GeneratedColumn<String>(
    'parentID',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<Status, String> status =
      GeneratedColumn<String>(
        'status',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<Status>($TaskItemsTable.$converterstatus);
  static const VerificationMeta _scheduledAtMeta = const VerificationMeta(
    'scheduledAt',
  );
  @override
  late final GeneratedColumn<int> scheduledAt = GeneratedColumn<int>(
    'scheduledAt',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _estimatedMinutesMeta = const VerificationMeta(
    'estimatedMinutes',
  );
  @override
  late final GeneratedColumn<int> estimatedMinutes = GeneratedColumn<int>(
    'estimatedMinutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recurrenceDaysMeta = const VerificationMeta(
    'recurrenceDays',
  );
  @override
  late final GeneratedColumn<int> recurrenceDays = GeneratedColumn<int>(
    'recurrenceDays',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _spawnedFromIDMeta = const VerificationMeta(
    'spawnedFromID',
  );
  @override
  late final GeneratedColumn<String> spawnedFromID = GeneratedColumn<String>(
    'spawnedFromID',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _trashedAtMeta = const VerificationMeta(
    'trashedAt',
  );
  @override
  late final GeneratedColumn<int> trashedAt = GeneratedColumn<int>(
    'trashedAt',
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
    'archivedAt',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusBeforeTrashMeta = const VerificationMeta(
    'statusBeforeTrash',
  );
  @override
  late final GeneratedColumn<String> statusBeforeTrash =
      GeneratedColumn<String>(
        'statusBeforeTrash',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _ekEventIdentifierMeta = const VerificationMeta(
    'ekEventIdentifier',
  );
  @override
  late final GeneratedColumn<String> ekEventIdentifier =
      GeneratedColumn<String>(
        'ekEventIdentifier',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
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
    'updatedAt',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    title,
    note,
    parentID,
    status,
    scheduledAt,
    estimatedMinutes,
    recurrenceDays,
    spawnedFromID,
    trashedAt,
    archivedAt,
    statusBeforeTrash,
    ekEventIdentifier,
    hlc,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'task_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<TaskItem> instance, {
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
    if (data.containsKey('parentID')) {
      context.handle(
        _parentIDMeta,
        parentID.isAcceptableOrUnknown(data['parentID']!, _parentIDMeta),
      );
    }
    if (data.containsKey('scheduledAt')) {
      context.handle(
        _scheduledAtMeta,
        scheduledAt.isAcceptableOrUnknown(
          data['scheduledAt']!,
          _scheduledAtMeta,
        ),
      );
    }
    if (data.containsKey('estimatedMinutes')) {
      context.handle(
        _estimatedMinutesMeta,
        estimatedMinutes.isAcceptableOrUnknown(
          data['estimatedMinutes']!,
          _estimatedMinutesMeta,
        ),
      );
    }
    if (data.containsKey('recurrenceDays')) {
      context.handle(
        _recurrenceDaysMeta,
        recurrenceDays.isAcceptableOrUnknown(
          data['recurrenceDays']!,
          _recurrenceDaysMeta,
        ),
      );
    }
    if (data.containsKey('spawnedFromID')) {
      context.handle(
        _spawnedFromIDMeta,
        spawnedFromID.isAcceptableOrUnknown(
          data['spawnedFromID']!,
          _spawnedFromIDMeta,
        ),
      );
    }
    if (data.containsKey('trashedAt')) {
      context.handle(
        _trashedAtMeta,
        trashedAt.isAcceptableOrUnknown(data['trashedAt']!, _trashedAtMeta),
      );
    }
    if (data.containsKey('archivedAt')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archivedAt']!, _archivedAtMeta),
      );
    }
    if (data.containsKey('statusBeforeTrash')) {
      context.handle(
        _statusBeforeTrashMeta,
        statusBeforeTrash.isAcceptableOrUnknown(
          data['statusBeforeTrash']!,
          _statusBeforeTrashMeta,
        ),
      );
    }
    if (data.containsKey('ekEventIdentifier')) {
      context.handle(
        _ekEventIdentifierMeta,
        ekEventIdentifier.isAcceptableOrUnknown(
          data['ekEventIdentifier']!,
          _ekEventIdentifierMeta,
        ),
      );
    }
    if (data.containsKey('hlc')) {
      context.handle(
        _hlcMeta,
        hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta),
      );
    } else if (isInserting) {
      context.missing(_hlcMeta);
    }
    if (data.containsKey('updatedAt')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updatedAt']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TaskItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TaskItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: $TaskItemsTable.$converterkind.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}kind'],
        )!,
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      parentID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parentID'],
      ),
      status: $TaskItemsTable.$converterstatus.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}status'],
        )!,
      ),
      scheduledAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}scheduledAt'],
      ),
      estimatedMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}estimatedMinutes'],
      ),
      recurrenceDays: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}recurrenceDays'],
      ),
      spawnedFromID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}spawnedFromID'],
      ),
      trashedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}trashedAt'],
      ),
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}archivedAt'],
      ),
      statusBeforeTrash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}statusBeforeTrash'],
      ),
      ekEventIdentifier: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ekEventIdentifier'],
      ),
      hlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hlc'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updatedAt'],
      )!,
    );
  }

  @override
  $TaskItemsTable createAlias(String alias) {
    return $TaskItemsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<Kind, String, String> $converterkind =
      const EnumNameConverter<Kind>(Kind.values);
  static JsonTypeConverter2<Status, String, String> $converterstatus =
      const EnumNameConverter<Status>(Status.values);
}

class TaskItem extends DataClass implements Insertable<TaskItem> {
  final String id;
  final Kind kind;
  final String title;
  final String? note;
  final String? parentID;
  final Status status;
  final int? scheduledAt;
  final int? estimatedMinutes;
  final int? recurrenceDays;

  /// 循环物化的后继实例指向来源实例的 id（前驱指针）；其余条目为空（schema.md）。
  final String? spawnedFromID;
  final int? trashedAt;

  /// 归档时间：月度时间线的分组与排序依据；原路恢复时清空（archive.md Gotchas）。
  final int? archivedAt;

  /// 进回收站前的 status：删除时写入，回收站恢复时写回并清空（schema.md）。
  final String? statusBeforeTrash;
  final String? ekEventIdentifier;
  final String hlc;
  final int updatedAt;
  const TaskItem({
    required this.id,
    required this.kind,
    required this.title,
    this.note,
    this.parentID,
    required this.status,
    this.scheduledAt,
    this.estimatedMinutes,
    this.recurrenceDays,
    this.spawnedFromID,
    this.trashedAt,
    this.archivedAt,
    this.statusBeforeTrash,
    this.ekEventIdentifier,
    required this.hlc,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    {
      map['kind'] = Variable<String>(
        $TaskItemsTable.$converterkind.toSql(kind),
      );
    }
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || parentID != null) {
      map['parentID'] = Variable<String>(parentID);
    }
    {
      map['status'] = Variable<String>(
        $TaskItemsTable.$converterstatus.toSql(status),
      );
    }
    if (!nullToAbsent || scheduledAt != null) {
      map['scheduledAt'] = Variable<int>(scheduledAt);
    }
    if (!nullToAbsent || estimatedMinutes != null) {
      map['estimatedMinutes'] = Variable<int>(estimatedMinutes);
    }
    if (!nullToAbsent || recurrenceDays != null) {
      map['recurrenceDays'] = Variable<int>(recurrenceDays);
    }
    if (!nullToAbsent || spawnedFromID != null) {
      map['spawnedFromID'] = Variable<String>(spawnedFromID);
    }
    if (!nullToAbsent || trashedAt != null) {
      map['trashedAt'] = Variable<int>(trashedAt);
    }
    if (!nullToAbsent || archivedAt != null) {
      map['archivedAt'] = Variable<int>(archivedAt);
    }
    if (!nullToAbsent || statusBeforeTrash != null) {
      map['statusBeforeTrash'] = Variable<String>(statusBeforeTrash);
    }
    if (!nullToAbsent || ekEventIdentifier != null) {
      map['ekEventIdentifier'] = Variable<String>(ekEventIdentifier);
    }
    map['hlc'] = Variable<String>(hlc);
    map['updatedAt'] = Variable<int>(updatedAt);
    return map;
  }

  TaskItemsCompanion toCompanion(bool nullToAbsent) {
    return TaskItemsCompanion(
      id: Value(id),
      kind: Value(kind),
      title: Value(title),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      parentID: parentID == null && nullToAbsent
          ? const Value.absent()
          : Value(parentID),
      status: Value(status),
      scheduledAt: scheduledAt == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduledAt),
      estimatedMinutes: estimatedMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(estimatedMinutes),
      recurrenceDays: recurrenceDays == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrenceDays),
      spawnedFromID: spawnedFromID == null && nullToAbsent
          ? const Value.absent()
          : Value(spawnedFromID),
      trashedAt: trashedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(trashedAt),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      statusBeforeTrash: statusBeforeTrash == null && nullToAbsent
          ? const Value.absent()
          : Value(statusBeforeTrash),
      ekEventIdentifier: ekEventIdentifier == null && nullToAbsent
          ? const Value.absent()
          : Value(ekEventIdentifier),
      hlc: Value(hlc),
      updatedAt: Value(updatedAt),
    );
  }

  factory TaskItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TaskItem(
      id: serializer.fromJson<String>(json['id']),
      kind: $TaskItemsTable.$converterkind.fromJson(
        serializer.fromJson<String>(json['kind']),
      ),
      title: serializer.fromJson<String>(json['title']),
      note: serializer.fromJson<String?>(json['note']),
      parentID: serializer.fromJson<String?>(json['parentID']),
      status: $TaskItemsTable.$converterstatus.fromJson(
        serializer.fromJson<String>(json['status']),
      ),
      scheduledAt: serializer.fromJson<int?>(json['scheduledAt']),
      estimatedMinutes: serializer.fromJson<int?>(json['estimatedMinutes']),
      recurrenceDays: serializer.fromJson<int?>(json['recurrenceDays']),
      spawnedFromID: serializer.fromJson<String?>(json['spawnedFromID']),
      trashedAt: serializer.fromJson<int?>(json['trashedAt']),
      archivedAt: serializer.fromJson<int?>(json['archivedAt']),
      statusBeforeTrash: serializer.fromJson<String?>(
        json['statusBeforeTrash'],
      ),
      ekEventIdentifier: serializer.fromJson<String?>(
        json['ekEventIdentifier'],
      ),
      hlc: serializer.fromJson<String>(json['hlc']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(
        $TaskItemsTable.$converterkind.toJson(kind),
      ),
      'title': serializer.toJson<String>(title),
      'note': serializer.toJson<String?>(note),
      'parentID': serializer.toJson<String?>(parentID),
      'status': serializer.toJson<String>(
        $TaskItemsTable.$converterstatus.toJson(status),
      ),
      'scheduledAt': serializer.toJson<int?>(scheduledAt),
      'estimatedMinutes': serializer.toJson<int?>(estimatedMinutes),
      'recurrenceDays': serializer.toJson<int?>(recurrenceDays),
      'spawnedFromID': serializer.toJson<String?>(spawnedFromID),
      'trashedAt': serializer.toJson<int?>(trashedAt),
      'archivedAt': serializer.toJson<int?>(archivedAt),
      'statusBeforeTrash': serializer.toJson<String?>(statusBeforeTrash),
      'ekEventIdentifier': serializer.toJson<String?>(ekEventIdentifier),
      'hlc': serializer.toJson<String>(hlc),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  TaskItem copyWith({
    String? id,
    Kind? kind,
    String? title,
    Value<String?> note = const Value.absent(),
    Value<String?> parentID = const Value.absent(),
    Status? status,
    Value<int?> scheduledAt = const Value.absent(),
    Value<int?> estimatedMinutes = const Value.absent(),
    Value<int?> recurrenceDays = const Value.absent(),
    Value<String?> spawnedFromID = const Value.absent(),
    Value<int?> trashedAt = const Value.absent(),
    Value<int?> archivedAt = const Value.absent(),
    Value<String?> statusBeforeTrash = const Value.absent(),
    Value<String?> ekEventIdentifier = const Value.absent(),
    String? hlc,
    int? updatedAt,
  }) => TaskItem(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    title: title ?? this.title,
    note: note.present ? note.value : this.note,
    parentID: parentID.present ? parentID.value : this.parentID,
    status: status ?? this.status,
    scheduledAt: scheduledAt.present ? scheduledAt.value : this.scheduledAt,
    estimatedMinutes: estimatedMinutes.present
        ? estimatedMinutes.value
        : this.estimatedMinutes,
    recurrenceDays: recurrenceDays.present
        ? recurrenceDays.value
        : this.recurrenceDays,
    spawnedFromID: spawnedFromID.present
        ? spawnedFromID.value
        : this.spawnedFromID,
    trashedAt: trashedAt.present ? trashedAt.value : this.trashedAt,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    statusBeforeTrash: statusBeforeTrash.present
        ? statusBeforeTrash.value
        : this.statusBeforeTrash,
    ekEventIdentifier: ekEventIdentifier.present
        ? ekEventIdentifier.value
        : this.ekEventIdentifier,
    hlc: hlc ?? this.hlc,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  TaskItem copyWithCompanion(TaskItemsCompanion data) {
    return TaskItem(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      title: data.title.present ? data.title.value : this.title,
      note: data.note.present ? data.note.value : this.note,
      parentID: data.parentID.present ? data.parentID.value : this.parentID,
      status: data.status.present ? data.status.value : this.status,
      scheduledAt: data.scheduledAt.present
          ? data.scheduledAt.value
          : this.scheduledAt,
      estimatedMinutes: data.estimatedMinutes.present
          ? data.estimatedMinutes.value
          : this.estimatedMinutes,
      recurrenceDays: data.recurrenceDays.present
          ? data.recurrenceDays.value
          : this.recurrenceDays,
      spawnedFromID: data.spawnedFromID.present
          ? data.spawnedFromID.value
          : this.spawnedFromID,
      trashedAt: data.trashedAt.present ? data.trashedAt.value : this.trashedAt,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      statusBeforeTrash: data.statusBeforeTrash.present
          ? data.statusBeforeTrash.value
          : this.statusBeforeTrash,
      ekEventIdentifier: data.ekEventIdentifier.present
          ? data.ekEventIdentifier.value
          : this.ekEventIdentifier,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TaskItem(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('title: $title, ')
          ..write('note: $note, ')
          ..write('parentID: $parentID, ')
          ..write('status: $status, ')
          ..write('scheduledAt: $scheduledAt, ')
          ..write('estimatedMinutes: $estimatedMinutes, ')
          ..write('recurrenceDays: $recurrenceDays, ')
          ..write('spawnedFromID: $spawnedFromID, ')
          ..write('trashedAt: $trashedAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('statusBeforeTrash: $statusBeforeTrash, ')
          ..write('ekEventIdentifier: $ekEventIdentifier, ')
          ..write('hlc: $hlc, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    title,
    note,
    parentID,
    status,
    scheduledAt,
    estimatedMinutes,
    recurrenceDays,
    spawnedFromID,
    trashedAt,
    archivedAt,
    statusBeforeTrash,
    ekEventIdentifier,
    hlc,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TaskItem &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.title == this.title &&
          other.note == this.note &&
          other.parentID == this.parentID &&
          other.status == this.status &&
          other.scheduledAt == this.scheduledAt &&
          other.estimatedMinutes == this.estimatedMinutes &&
          other.recurrenceDays == this.recurrenceDays &&
          other.spawnedFromID == this.spawnedFromID &&
          other.trashedAt == this.trashedAt &&
          other.archivedAt == this.archivedAt &&
          other.statusBeforeTrash == this.statusBeforeTrash &&
          other.ekEventIdentifier == this.ekEventIdentifier &&
          other.hlc == this.hlc &&
          other.updatedAt == this.updatedAt);
}

class TaskItemsCompanion extends UpdateCompanion<TaskItem> {
  final Value<String> id;
  final Value<Kind> kind;
  final Value<String> title;
  final Value<String?> note;
  final Value<String?> parentID;
  final Value<Status> status;
  final Value<int?> scheduledAt;
  final Value<int?> estimatedMinutes;
  final Value<int?> recurrenceDays;
  final Value<String?> spawnedFromID;
  final Value<int?> trashedAt;
  final Value<int?> archivedAt;
  final Value<String?> statusBeforeTrash;
  final Value<String?> ekEventIdentifier;
  final Value<String> hlc;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const TaskItemsCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.title = const Value.absent(),
    this.note = const Value.absent(),
    this.parentID = const Value.absent(),
    this.status = const Value.absent(),
    this.scheduledAt = const Value.absent(),
    this.estimatedMinutes = const Value.absent(),
    this.recurrenceDays = const Value.absent(),
    this.spawnedFromID = const Value.absent(),
    this.trashedAt = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.statusBeforeTrash = const Value.absent(),
    this.ekEventIdentifier = const Value.absent(),
    this.hlc = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TaskItemsCompanion.insert({
    required String id,
    required Kind kind,
    required String title,
    this.note = const Value.absent(),
    this.parentID = const Value.absent(),
    required Status status,
    this.scheduledAt = const Value.absent(),
    this.estimatedMinutes = const Value.absent(),
    this.recurrenceDays = const Value.absent(),
    this.spawnedFromID = const Value.absent(),
    this.trashedAt = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.statusBeforeTrash = const Value.absent(),
    this.ekEventIdentifier = const Value.absent(),
    required String hlc,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       title = Value(title),
       status = Value(status),
       hlc = Value(hlc),
       updatedAt = Value(updatedAt);
  static Insertable<TaskItem> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<String>? title,
    Expression<String>? note,
    Expression<String>? parentID,
    Expression<String>? status,
    Expression<int>? scheduledAt,
    Expression<int>? estimatedMinutes,
    Expression<int>? recurrenceDays,
    Expression<String>? spawnedFromID,
    Expression<int>? trashedAt,
    Expression<int>? archivedAt,
    Expression<String>? statusBeforeTrash,
    Expression<String>? ekEventIdentifier,
    Expression<String>? hlc,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (title != null) 'title': title,
      if (note != null) 'note': note,
      if (parentID != null) 'parentID': parentID,
      if (status != null) 'status': status,
      if (scheduledAt != null) 'scheduledAt': scheduledAt,
      if (estimatedMinutes != null) 'estimatedMinutes': estimatedMinutes,
      if (recurrenceDays != null) 'recurrenceDays': recurrenceDays,
      if (spawnedFromID != null) 'spawnedFromID': spawnedFromID,
      if (trashedAt != null) 'trashedAt': trashedAt,
      if (archivedAt != null) 'archivedAt': archivedAt,
      if (statusBeforeTrash != null) 'statusBeforeTrash': statusBeforeTrash,
      if (ekEventIdentifier != null) 'ekEventIdentifier': ekEventIdentifier,
      if (hlc != null) 'hlc': hlc,
      if (updatedAt != null) 'updatedAt': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TaskItemsCompanion copyWith({
    Value<String>? id,
    Value<Kind>? kind,
    Value<String>? title,
    Value<String?>? note,
    Value<String?>? parentID,
    Value<Status>? status,
    Value<int?>? scheduledAt,
    Value<int?>? estimatedMinutes,
    Value<int?>? recurrenceDays,
    Value<String?>? spawnedFromID,
    Value<int?>? trashedAt,
    Value<int?>? archivedAt,
    Value<String?>? statusBeforeTrash,
    Value<String?>? ekEventIdentifier,
    Value<String>? hlc,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return TaskItemsCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      note: note ?? this.note,
      parentID: parentID ?? this.parentID,
      status: status ?? this.status,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      recurrenceDays: recurrenceDays ?? this.recurrenceDays,
      spawnedFromID: spawnedFromID ?? this.spawnedFromID,
      trashedAt: trashedAt ?? this.trashedAt,
      archivedAt: archivedAt ?? this.archivedAt,
      statusBeforeTrash: statusBeforeTrash ?? this.statusBeforeTrash,
      ekEventIdentifier: ekEventIdentifier ?? this.ekEventIdentifier,
      hlc: hlc ?? this.hlc,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(
        $TaskItemsTable.$converterkind.toSql(kind.value),
      );
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (parentID.present) {
      map['parentID'] = Variable<String>(parentID.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(
        $TaskItemsTable.$converterstatus.toSql(status.value),
      );
    }
    if (scheduledAt.present) {
      map['scheduledAt'] = Variable<int>(scheduledAt.value);
    }
    if (estimatedMinutes.present) {
      map['estimatedMinutes'] = Variable<int>(estimatedMinutes.value);
    }
    if (recurrenceDays.present) {
      map['recurrenceDays'] = Variable<int>(recurrenceDays.value);
    }
    if (spawnedFromID.present) {
      map['spawnedFromID'] = Variable<String>(spawnedFromID.value);
    }
    if (trashedAt.present) {
      map['trashedAt'] = Variable<int>(trashedAt.value);
    }
    if (archivedAt.present) {
      map['archivedAt'] = Variable<int>(archivedAt.value);
    }
    if (statusBeforeTrash.present) {
      map['statusBeforeTrash'] = Variable<String>(statusBeforeTrash.value);
    }
    if (ekEventIdentifier.present) {
      map['ekEventIdentifier'] = Variable<String>(ekEventIdentifier.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (updatedAt.present) {
      map['updatedAt'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskItemsCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('title: $title, ')
          ..write('note: $note, ')
          ..write('parentID: $parentID, ')
          ..write('status: $status, ')
          ..write('scheduledAt: $scheduledAt, ')
          ..write('estimatedMinutes: $estimatedMinutes, ')
          ..write('recurrenceDays: $recurrenceDays, ')
          ..write('spawnedFromID: $spawnedFromID, ')
          ..write('trashedAt: $trashedAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('statusBeforeTrash: $statusBeforeTrash, ')
          ..write('ekEventIdentifier: $ekEventIdentifier, ')
          ..write('hlc: $hlc, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TagsTable extends Tags with TableInfo<$TagsTable, Tag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
  static const VerificationMeta _parentIDMeta = const VerificationMeta(
    'parentID',
  );
  @override
  late final GeneratedColumn<String> parentID = GeneratedColumn<String>(
    'parentID',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isGroupMeta = const VerificationMeta(
    'isGroup',
  );
  @override
  late final GeneratedColumn<bool> isGroup = GeneratedColumn<bool>(
    'isGroup',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("isGroup" IN (0, 1))',
    ),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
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
    'updatedAt',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    parentID,
    isGroup,
    deleted,
    hlc,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<Tag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('parentID')) {
      context.handle(
        _parentIDMeta,
        parentID.isAcceptableOrUnknown(data['parentID']!, _parentIDMeta),
      );
    }
    if (data.containsKey('isGroup')) {
      context.handle(
        _isGroupMeta,
        isGroup.isAcceptableOrUnknown(data['isGroup']!, _isGroupMeta),
      );
    } else if (isInserting) {
      context.missing(_isGroupMeta);
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('hlc')) {
      context.handle(
        _hlcMeta,
        hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta),
      );
    } else if (isInserting) {
      context.missing(_hlcMeta);
    }
    if (data.containsKey('updatedAt')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updatedAt']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Tag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Tag(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      parentID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parentID'],
      ),
      isGroup: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}isGroup'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      hlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hlc'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updatedAt'],
      )!,
    );
  }

  @override
  $TagsTable createAlias(String alias) {
    return $TagsTable(attachedDatabase, alias);
  }
}

class Tag extends DataClass implements Insertable<Tag> {
  final String id;
  final String name;

  /// 两级分组的父子边：子标签指向所属组（tags.md two-level-groups）。
  /// 组自身与未分组标签该列为空；显示记法 #组/标签 为派生，不入名。
  final String? parentID;
  final bool isGroup;
  final bool deleted;
  final String hlc;
  final int updatedAt;
  const Tag({
    required this.id,
    required this.name,
    this.parentID,
    required this.isGroup,
    required this.deleted,
    required this.hlc,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || parentID != null) {
      map['parentID'] = Variable<String>(parentID);
    }
    map['isGroup'] = Variable<bool>(isGroup);
    map['deleted'] = Variable<bool>(deleted);
    map['hlc'] = Variable<String>(hlc);
    map['updatedAt'] = Variable<int>(updatedAt);
    return map;
  }

  TagsCompanion toCompanion(bool nullToAbsent) {
    return TagsCompanion(
      id: Value(id),
      name: Value(name),
      parentID: parentID == null && nullToAbsent
          ? const Value.absent()
          : Value(parentID),
      isGroup: Value(isGroup),
      deleted: Value(deleted),
      hlc: Value(hlc),
      updatedAt: Value(updatedAt),
    );
  }

  factory Tag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Tag(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      parentID: serializer.fromJson<String?>(json['parentID']),
      isGroup: serializer.fromJson<bool>(json['isGroup']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      hlc: serializer.fromJson<String>(json['hlc']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'parentID': serializer.toJson<String?>(parentID),
      'isGroup': serializer.toJson<bool>(isGroup),
      'deleted': serializer.toJson<bool>(deleted),
      'hlc': serializer.toJson<String>(hlc),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  Tag copyWith({
    String? id,
    String? name,
    Value<String?> parentID = const Value.absent(),
    bool? isGroup,
    bool? deleted,
    String? hlc,
    int? updatedAt,
  }) => Tag(
    id: id ?? this.id,
    name: name ?? this.name,
    parentID: parentID.present ? parentID.value : this.parentID,
    isGroup: isGroup ?? this.isGroup,
    deleted: deleted ?? this.deleted,
    hlc: hlc ?? this.hlc,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  Tag copyWithCompanion(TagsCompanion data) {
    return Tag(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      parentID: data.parentID.present ? data.parentID.value : this.parentID,
      isGroup: data.isGroup.present ? data.isGroup.value : this.isGroup,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Tag(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('parentID: $parentID, ')
          ..write('isGroup: $isGroup, ')
          ..write('deleted: $deleted, ')
          ..write('hlc: $hlc, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, parentID, isGroup, deleted, hlc, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Tag &&
          other.id == this.id &&
          other.name == this.name &&
          other.parentID == this.parentID &&
          other.isGroup == this.isGroup &&
          other.deleted == this.deleted &&
          other.hlc == this.hlc &&
          other.updatedAt == this.updatedAt);
}

class TagsCompanion extends UpdateCompanion<Tag> {
  final Value<String> id;
  final Value<String> name;
  final Value<String?> parentID;
  final Value<bool> isGroup;
  final Value<bool> deleted;
  final Value<String> hlc;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const TagsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.parentID = const Value.absent(),
    this.isGroup = const Value.absent(),
    this.deleted = const Value.absent(),
    this.hlc = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TagsCompanion.insert({
    required String id,
    required String name,
    this.parentID = const Value.absent(),
    required bool isGroup,
    this.deleted = const Value.absent(),
    required String hlc,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       isGroup = Value(isGroup),
       hlc = Value(hlc),
       updatedAt = Value(updatedAt);
  static Insertable<Tag> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? parentID,
    Expression<bool>? isGroup,
    Expression<bool>? deleted,
    Expression<String>? hlc,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (parentID != null) 'parentID': parentID,
      if (isGroup != null) 'isGroup': isGroup,
      if (deleted != null) 'deleted': deleted,
      if (hlc != null) 'hlc': hlc,
      if (updatedAt != null) 'updatedAt': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TagsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String?>? parentID,
    Value<bool>? isGroup,
    Value<bool>? deleted,
    Value<String>? hlc,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return TagsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      parentID: parentID ?? this.parentID,
      isGroup: isGroup ?? this.isGroup,
      deleted: deleted ?? this.deleted,
      hlc: hlc ?? this.hlc,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (parentID.present) {
      map['parentID'] = Variable<String>(parentID.value);
    }
    if (isGroup.present) {
      map['isGroup'] = Variable<bool>(isGroup.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (updatedAt.present) {
      map['updatedAt'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TagsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('parentID: $parentID, ')
          ..write('isGroup: $isGroup, ')
          ..write('deleted: $deleted, ')
          ..write('hlc: $hlc, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ItemTagsTable extends ItemTags with TableInfo<$ItemTagsTable, ItemTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ItemTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _itemIDMeta = const VerificationMeta('itemID');
  @override
  late final GeneratedColumn<String> itemID = GeneratedColumn<String>(
    'itemID',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tagIDMeta = const VerificationMeta('tagID');
  @override
  late final GeneratedColumn<String> tagID = GeneratedColumn<String>(
    'tagID',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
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
    'updatedAt',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [itemID, tagID, hlc, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'item_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<ItemTag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('itemID')) {
      context.handle(
        _itemIDMeta,
        itemID.isAcceptableOrUnknown(data['itemID']!, _itemIDMeta),
      );
    } else if (isInserting) {
      context.missing(_itemIDMeta);
    }
    if (data.containsKey('tagID')) {
      context.handle(
        _tagIDMeta,
        tagID.isAcceptableOrUnknown(data['tagID']!, _tagIDMeta),
      );
    } else if (isInserting) {
      context.missing(_tagIDMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(
        _hlcMeta,
        hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta),
      );
    } else if (isInserting) {
      context.missing(_hlcMeta);
    }
    if (data.containsKey('updatedAt')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updatedAt']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {itemID, tagID};
  @override
  ItemTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ItemTag(
      itemID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}itemID'],
      )!,
      tagID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tagID'],
      )!,
      hlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hlc'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updatedAt'],
      )!,
    );
  }

  @override
  $ItemTagsTable createAlias(String alias) {
    return $ItemTagsTable(attachedDatabase, alias);
  }
}

class ItemTag extends DataClass implements Insertable<ItemTag> {
  final String itemID;
  final String tagID;
  final String hlc;
  final int updatedAt;
  const ItemTag({
    required this.itemID,
    required this.tagID,
    required this.hlc,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['itemID'] = Variable<String>(itemID);
    map['tagID'] = Variable<String>(tagID);
    map['hlc'] = Variable<String>(hlc);
    map['updatedAt'] = Variable<int>(updatedAt);
    return map;
  }

  ItemTagsCompanion toCompanion(bool nullToAbsent) {
    return ItemTagsCompanion(
      itemID: Value(itemID),
      tagID: Value(tagID),
      hlc: Value(hlc),
      updatedAt: Value(updatedAt),
    );
  }

  factory ItemTag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ItemTag(
      itemID: serializer.fromJson<String>(json['itemID']),
      tagID: serializer.fromJson<String>(json['tagID']),
      hlc: serializer.fromJson<String>(json['hlc']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'itemID': serializer.toJson<String>(itemID),
      'tagID': serializer.toJson<String>(tagID),
      'hlc': serializer.toJson<String>(hlc),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  ItemTag copyWith({
    String? itemID,
    String? tagID,
    String? hlc,
    int? updatedAt,
  }) => ItemTag(
    itemID: itemID ?? this.itemID,
    tagID: tagID ?? this.tagID,
    hlc: hlc ?? this.hlc,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ItemTag copyWithCompanion(ItemTagsCompanion data) {
    return ItemTag(
      itemID: data.itemID.present ? data.itemID.value : this.itemID,
      tagID: data.tagID.present ? data.tagID.value : this.tagID,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ItemTag(')
          ..write('itemID: $itemID, ')
          ..write('tagID: $tagID, ')
          ..write('hlc: $hlc, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(itemID, tagID, hlc, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ItemTag &&
          other.itemID == this.itemID &&
          other.tagID == this.tagID &&
          other.hlc == this.hlc &&
          other.updatedAt == this.updatedAt);
}

class ItemTagsCompanion extends UpdateCompanion<ItemTag> {
  final Value<String> itemID;
  final Value<String> tagID;
  final Value<String> hlc;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const ItemTagsCompanion({
    this.itemID = const Value.absent(),
    this.tagID = const Value.absent(),
    this.hlc = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ItemTagsCompanion.insert({
    required String itemID,
    required String tagID,
    required String hlc,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : itemID = Value(itemID),
       tagID = Value(tagID),
       hlc = Value(hlc),
       updatedAt = Value(updatedAt);
  static Insertable<ItemTag> custom({
    Expression<String>? itemID,
    Expression<String>? tagID,
    Expression<String>? hlc,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (itemID != null) 'itemID': itemID,
      if (tagID != null) 'tagID': tagID,
      if (hlc != null) 'hlc': hlc,
      if (updatedAt != null) 'updatedAt': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ItemTagsCompanion copyWith({
    Value<String>? itemID,
    Value<String>? tagID,
    Value<String>? hlc,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return ItemTagsCompanion(
      itemID: itemID ?? this.itemID,
      tagID: tagID ?? this.tagID,
      hlc: hlc ?? this.hlc,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (itemID.present) {
      map['itemID'] = Variable<String>(itemID.value);
    }
    if (tagID.present) {
      map['tagID'] = Variable<String>(tagID.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (updatedAt.present) {
      map['updatedAt'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ItemTagsCompanion(')
          ..write('itemID: $itemID, ')
          ..write('tagID: $tagID, ')
          ..write('hlc: $hlc, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TombstonesTable extends Tombstones
    with TableInfo<$TombstonesTable, Tombstone> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TombstonesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _recordTypeMeta = const VerificationMeta(
    'recordType',
  );
  @override
  late final GeneratedColumn<String> recordType = GeneratedColumn<String>(
    'recordType',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordIDMeta = const VerificationMeta(
    'recordID',
  );
  @override
  late final GeneratedColumn<String> recordID = GeneratedColumn<String>(
    'recordID',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deletedAt',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [recordType, recordID, hlc, deletedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tombstones';
  @override
  VerificationContext validateIntegrity(
    Insertable<Tombstone> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('recordType')) {
      context.handle(
        _recordTypeMeta,
        recordType.isAcceptableOrUnknown(data['recordType']!, _recordTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_recordTypeMeta);
    }
    if (data.containsKey('recordID')) {
      context.handle(
        _recordIDMeta,
        recordID.isAcceptableOrUnknown(data['recordID']!, _recordIDMeta),
      );
    } else if (isInserting) {
      context.missing(_recordIDMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(
        _hlcMeta,
        hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta),
      );
    } else if (isInserting) {
      context.missing(_hlcMeta);
    }
    if (data.containsKey('deletedAt')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deletedAt']!, _deletedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_deletedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {recordType, recordID};
  @override
  Tombstone map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Tombstone(
      recordType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recordType'],
      )!,
      recordID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recordID'],
      )!,
      hlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hlc'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deletedAt'],
      )!,
    );
  }

  @override
  $TombstonesTable createAlias(String alias) {
    return $TombstonesTable(attachedDatabase, alias);
  }
}

class Tombstone extends DataClass implements Insertable<Tombstone> {
  final String recordType;
  final String recordID;
  final String hlc;
  final int deletedAt;
  const Tombstone({
    required this.recordType,
    required this.recordID,
    required this.hlc,
    required this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['recordType'] = Variable<String>(recordType);
    map['recordID'] = Variable<String>(recordID);
    map['hlc'] = Variable<String>(hlc);
    map['deletedAt'] = Variable<int>(deletedAt);
    return map;
  }

  TombstonesCompanion toCompanion(bool nullToAbsent) {
    return TombstonesCompanion(
      recordType: Value(recordType),
      recordID: Value(recordID),
      hlc: Value(hlc),
      deletedAt: Value(deletedAt),
    );
  }

  factory Tombstone.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Tombstone(
      recordType: serializer.fromJson<String>(json['recordType']),
      recordID: serializer.fromJson<String>(json['recordID']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deletedAt: serializer.fromJson<int>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'recordType': serializer.toJson<String>(recordType),
      'recordID': serializer.toJson<String>(recordID),
      'hlc': serializer.toJson<String>(hlc),
      'deletedAt': serializer.toJson<int>(deletedAt),
    };
  }

  Tombstone copyWith({
    String? recordType,
    String? recordID,
    String? hlc,
    int? deletedAt,
  }) => Tombstone(
    recordType: recordType ?? this.recordType,
    recordID: recordID ?? this.recordID,
    hlc: hlc ?? this.hlc,
    deletedAt: deletedAt ?? this.deletedAt,
  );
  Tombstone copyWithCompanion(TombstonesCompanion data) {
    return Tombstone(
      recordType: data.recordType.present
          ? data.recordType.value
          : this.recordType,
      recordID: data.recordID.present ? data.recordID.value : this.recordID,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Tombstone(')
          ..write('recordType: $recordType, ')
          ..write('recordID: $recordID, ')
          ..write('hlc: $hlc, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(recordType, recordID, hlc, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Tombstone &&
          other.recordType == this.recordType &&
          other.recordID == this.recordID &&
          other.hlc == this.hlc &&
          other.deletedAt == this.deletedAt);
}

class TombstonesCompanion extends UpdateCompanion<Tombstone> {
  final Value<String> recordType;
  final Value<String> recordID;
  final Value<String> hlc;
  final Value<int> deletedAt;
  final Value<int> rowid;
  const TombstonesCompanion({
    this.recordType = const Value.absent(),
    this.recordID = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TombstonesCompanion.insert({
    required String recordType,
    required String recordID,
    required String hlc,
    required int deletedAt,
    this.rowid = const Value.absent(),
  }) : recordType = Value(recordType),
       recordID = Value(recordID),
       hlc = Value(hlc),
       deletedAt = Value(deletedAt);
  static Insertable<Tombstone> custom({
    Expression<String>? recordType,
    Expression<String>? recordID,
    Expression<String>? hlc,
    Expression<int>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (recordType != null) 'recordType': recordType,
      if (recordID != null) 'recordID': recordID,
      if (hlc != null) 'hlc': hlc,
      if (deletedAt != null) 'deletedAt': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TombstonesCompanion copyWith({
    Value<String>? recordType,
    Value<String>? recordID,
    Value<String>? hlc,
    Value<int>? deletedAt,
    Value<int>? rowid,
  }) {
    return TombstonesCompanion(
      recordType: recordType ?? this.recordType,
      recordID: recordID ?? this.recordID,
      hlc: hlc ?? this.hlc,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (recordType.present) {
      map['recordType'] = Variable<String>(recordType.value);
    }
    if (recordID.present) {
      map['recordID'] = Variable<String>(recordID.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deletedAt.present) {
      map['deletedAt'] = Variable<int>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TombstonesCompanion(')
          ..write('recordType: $recordType, ')
          ..write('recordID: $recordID, ')
          ..write('hlc: $hlc, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncPeersTable extends SyncPeers
    with TableInfo<$SyncPeersTable, SyncPeer> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncPeersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _peerIDMeta = const VerificationMeta('peerID');
  @override
  late final GeneratedColumn<String> peerID = GeneratedColumn<String>(
    'peerID',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'displayName',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _platformMeta = const VerificationMeta(
    'platform',
  );
  @override
  late final GeneratedColumn<String> platform = GeneratedColumn<String>(
    'platform',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSyncHLCMeta = const VerificationMeta(
    'lastSyncHLC',
  );
  @override
  late final GeneratedColumn<String> lastSyncHLC = GeneratedColumn<String>(
    'lastSyncHLC',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSyncAtMeta = const VerificationMeta(
    'lastSyncAt',
  );
  @override
  late final GeneratedColumn<int> lastSyncAt = GeneratedColumn<int>(
    'lastSyncAt',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    peerID,
    displayName,
    platform,
    lastSyncHLC,
    lastSyncAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_peers';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncPeer> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('peerID')) {
      context.handle(
        _peerIDMeta,
        peerID.isAcceptableOrUnknown(data['peerID']!, _peerIDMeta),
      );
    } else if (isInserting) {
      context.missing(_peerIDMeta);
    }
    if (data.containsKey('displayName')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['displayName']!,
          _displayNameMeta,
        ),
      );
    }
    if (data.containsKey('platform')) {
      context.handle(
        _platformMeta,
        platform.isAcceptableOrUnknown(data['platform']!, _platformMeta),
      );
    }
    if (data.containsKey('lastSyncHLC')) {
      context.handle(
        _lastSyncHLCMeta,
        lastSyncHLC.isAcceptableOrUnknown(
          data['lastSyncHLC']!,
          _lastSyncHLCMeta,
        ),
      );
    }
    if (data.containsKey('lastSyncAt')) {
      context.handle(
        _lastSyncAtMeta,
        lastSyncAt.isAcceptableOrUnknown(data['lastSyncAt']!, _lastSyncAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {peerID};
  @override
  SyncPeer map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncPeer(
      peerID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}peerID'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}displayName'],
      ),
      platform: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform'],
      ),
      lastSyncHLC: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lastSyncHLC'],
      ),
      lastSyncAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}lastSyncAt'],
      ),
    );
  }

  @override
  $SyncPeersTable createAlias(String alias) {
    return $SyncPeersTable(attachedDatabase, alias);
  }
}

class SyncPeer extends DataClass implements Insertable<SyncPeer> {
  final String peerID;
  final String? displayName;
  final String? platform;
  final String? lastSyncHLC;
  final int? lastSyncAt;
  const SyncPeer({
    required this.peerID,
    this.displayName,
    this.platform,
    this.lastSyncHLC,
    this.lastSyncAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['peerID'] = Variable<String>(peerID);
    if (!nullToAbsent || displayName != null) {
      map['displayName'] = Variable<String>(displayName);
    }
    if (!nullToAbsent || platform != null) {
      map['platform'] = Variable<String>(platform);
    }
    if (!nullToAbsent || lastSyncHLC != null) {
      map['lastSyncHLC'] = Variable<String>(lastSyncHLC);
    }
    if (!nullToAbsent || lastSyncAt != null) {
      map['lastSyncAt'] = Variable<int>(lastSyncAt);
    }
    return map;
  }

  SyncPeersCompanion toCompanion(bool nullToAbsent) {
    return SyncPeersCompanion(
      peerID: Value(peerID),
      displayName: displayName == null && nullToAbsent
          ? const Value.absent()
          : Value(displayName),
      platform: platform == null && nullToAbsent
          ? const Value.absent()
          : Value(platform),
      lastSyncHLC: lastSyncHLC == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncHLC),
      lastSyncAt: lastSyncAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncAt),
    );
  }

  factory SyncPeer.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncPeer(
      peerID: serializer.fromJson<String>(json['peerID']),
      displayName: serializer.fromJson<String?>(json['displayName']),
      platform: serializer.fromJson<String?>(json['platform']),
      lastSyncHLC: serializer.fromJson<String?>(json['lastSyncHLC']),
      lastSyncAt: serializer.fromJson<int?>(json['lastSyncAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'peerID': serializer.toJson<String>(peerID),
      'displayName': serializer.toJson<String?>(displayName),
      'platform': serializer.toJson<String?>(platform),
      'lastSyncHLC': serializer.toJson<String?>(lastSyncHLC),
      'lastSyncAt': serializer.toJson<int?>(lastSyncAt),
    };
  }

  SyncPeer copyWith({
    String? peerID,
    Value<String?> displayName = const Value.absent(),
    Value<String?> platform = const Value.absent(),
    Value<String?> lastSyncHLC = const Value.absent(),
    Value<int?> lastSyncAt = const Value.absent(),
  }) => SyncPeer(
    peerID: peerID ?? this.peerID,
    displayName: displayName.present ? displayName.value : this.displayName,
    platform: platform.present ? platform.value : this.platform,
    lastSyncHLC: lastSyncHLC.present ? lastSyncHLC.value : this.lastSyncHLC,
    lastSyncAt: lastSyncAt.present ? lastSyncAt.value : this.lastSyncAt,
  );
  SyncPeer copyWithCompanion(SyncPeersCompanion data) {
    return SyncPeer(
      peerID: data.peerID.present ? data.peerID.value : this.peerID,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      platform: data.platform.present ? data.platform.value : this.platform,
      lastSyncHLC: data.lastSyncHLC.present
          ? data.lastSyncHLC.value
          : this.lastSyncHLC,
      lastSyncAt: data.lastSyncAt.present
          ? data.lastSyncAt.value
          : this.lastSyncAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncPeer(')
          ..write('peerID: $peerID, ')
          ..write('displayName: $displayName, ')
          ..write('platform: $platform, ')
          ..write('lastSyncHLC: $lastSyncHLC, ')
          ..write('lastSyncAt: $lastSyncAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(peerID, displayName, platform, lastSyncHLC, lastSyncAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncPeer &&
          other.peerID == this.peerID &&
          other.displayName == this.displayName &&
          other.platform == this.platform &&
          other.lastSyncHLC == this.lastSyncHLC &&
          other.lastSyncAt == this.lastSyncAt);
}

class SyncPeersCompanion extends UpdateCompanion<SyncPeer> {
  final Value<String> peerID;
  final Value<String?> displayName;
  final Value<String?> platform;
  final Value<String?> lastSyncHLC;
  final Value<int?> lastSyncAt;
  final Value<int> rowid;
  const SyncPeersCompanion({
    this.peerID = const Value.absent(),
    this.displayName = const Value.absent(),
    this.platform = const Value.absent(),
    this.lastSyncHLC = const Value.absent(),
    this.lastSyncAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncPeersCompanion.insert({
    required String peerID,
    this.displayName = const Value.absent(),
    this.platform = const Value.absent(),
    this.lastSyncHLC = const Value.absent(),
    this.lastSyncAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : peerID = Value(peerID);
  static Insertable<SyncPeer> custom({
    Expression<String>? peerID,
    Expression<String>? displayName,
    Expression<String>? platform,
    Expression<String>? lastSyncHLC,
    Expression<int>? lastSyncAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (peerID != null) 'peerID': peerID,
      if (displayName != null) 'displayName': displayName,
      if (platform != null) 'platform': platform,
      if (lastSyncHLC != null) 'lastSyncHLC': lastSyncHLC,
      if (lastSyncAt != null) 'lastSyncAt': lastSyncAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncPeersCompanion copyWith({
    Value<String>? peerID,
    Value<String?>? displayName,
    Value<String?>? platform,
    Value<String?>? lastSyncHLC,
    Value<int?>? lastSyncAt,
    Value<int>? rowid,
  }) {
    return SyncPeersCompanion(
      peerID: peerID ?? this.peerID,
      displayName: displayName ?? this.displayName,
      platform: platform ?? this.platform,
      lastSyncHLC: lastSyncHLC ?? this.lastSyncHLC,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (peerID.present) {
      map['peerID'] = Variable<String>(peerID.value);
    }
    if (displayName.present) {
      map['displayName'] = Variable<String>(displayName.value);
    }
    if (platform.present) {
      map['platform'] = Variable<String>(platform.value);
    }
    if (lastSyncHLC.present) {
      map['lastSyncHLC'] = Variable<String>(lastSyncHLC.value);
    }
    if (lastSyncAt.present) {
      map['lastSyncAt'] = Variable<int>(lastSyncAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncPeersCompanion(')
          ..write('peerID: $peerID, ')
          ..write('displayName: $displayName, ')
          ..write('platform: $platform, ')
          ..write('lastSyncHLC: $lastSyncHLC, ')
          ..write('lastSyncAt: $lastSyncAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncLogTable extends SyncLog with TableInfo<$SyncLogTable, SyncLogData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncLogTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<int> at = GeneratedColumn<int>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta(
    'direction',
  );
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _peerIDMeta = const VerificationMeta('peerID');
  @override
  late final GeneratedColumn<String> peerID = GeneratedColumn<String>(
    'peerID',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recordTypeMeta = const VerificationMeta(
    'recordType',
  );
  @override
  late final GeneratedColumn<String> recordType = GeneratedColumn<String>(
    'recordType',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordIDMeta = const VerificationMeta(
    'recordID',
  );
  @override
  late final GeneratedColumn<String> recordID = GeneratedColumn<String>(
    'recordID',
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
  static const VerificationMeta _detailMeta = const VerificationMeta('detail');
  @override
  late final GeneratedColumn<String> detail = GeneratedColumn<String>(
    'detail',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    seq,
    at,
    direction,
    peerID,
    recordType,
    recordID,
    action,
    detail,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_log';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncLogData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('peerID')) {
      context.handle(
        _peerIDMeta,
        peerID.isAcceptableOrUnknown(data['peerID']!, _peerIDMeta),
      );
    }
    if (data.containsKey('recordType')) {
      context.handle(
        _recordTypeMeta,
        recordType.isAcceptableOrUnknown(data['recordType']!, _recordTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_recordTypeMeta);
    }
    if (data.containsKey('recordID')) {
      context.handle(
        _recordIDMeta,
        recordID.isAcceptableOrUnknown(data['recordID']!, _recordIDMeta),
      );
    } else if (isInserting) {
      context.missing(_recordIDMeta);
    }
    if (data.containsKey('action')) {
      context.handle(
        _actionMeta,
        action.isAcceptableOrUnknown(data['action']!, _actionMeta),
      );
    } else if (isInserting) {
      context.missing(_actionMeta);
    }
    if (data.containsKey('detail')) {
      context.handle(
        _detailMeta,
        detail.isAcceptableOrUnknown(data['detail']!, _detailMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {seq};
  @override
  SyncLogData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncLogData(
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      )!,
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}at'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      peerID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}peerID'],
      ),
      recordType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recordType'],
      )!,
      recordID: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recordID'],
      )!,
      action: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}action'],
      )!,
      detail: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}detail'],
      ),
    );
  }

  @override
  $SyncLogTable createAlias(String alias) {
    return $SyncLogTable(attachedDatabase, alias);
  }
}

class SyncLogData extends DataClass implements Insertable<SyncLogData> {
  final int seq;
  final int at;
  final String direction;
  final String? peerID;
  final String recordType;
  final String recordID;
  final String action;
  final String? detail;
  const SyncLogData({
    required this.seq,
    required this.at,
    required this.direction,
    this.peerID,
    required this.recordType,
    required this.recordID,
    required this.action,
    this.detail,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['seq'] = Variable<int>(seq);
    map['at'] = Variable<int>(at);
    map['direction'] = Variable<String>(direction);
    if (!nullToAbsent || peerID != null) {
      map['peerID'] = Variable<String>(peerID);
    }
    map['recordType'] = Variable<String>(recordType);
    map['recordID'] = Variable<String>(recordID);
    map['action'] = Variable<String>(action);
    if (!nullToAbsent || detail != null) {
      map['detail'] = Variable<String>(detail);
    }
    return map;
  }

  SyncLogCompanion toCompanion(bool nullToAbsent) {
    return SyncLogCompanion(
      seq: Value(seq),
      at: Value(at),
      direction: Value(direction),
      peerID: peerID == null && nullToAbsent
          ? const Value.absent()
          : Value(peerID),
      recordType: Value(recordType),
      recordID: Value(recordID),
      action: Value(action),
      detail: detail == null && nullToAbsent
          ? const Value.absent()
          : Value(detail),
    );
  }

  factory SyncLogData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncLogData(
      seq: serializer.fromJson<int>(json['seq']),
      at: serializer.fromJson<int>(json['at']),
      direction: serializer.fromJson<String>(json['direction']),
      peerID: serializer.fromJson<String?>(json['peerID']),
      recordType: serializer.fromJson<String>(json['recordType']),
      recordID: serializer.fromJson<String>(json['recordID']),
      action: serializer.fromJson<String>(json['action']),
      detail: serializer.fromJson<String?>(json['detail']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'seq': serializer.toJson<int>(seq),
      'at': serializer.toJson<int>(at),
      'direction': serializer.toJson<String>(direction),
      'peerID': serializer.toJson<String?>(peerID),
      'recordType': serializer.toJson<String>(recordType),
      'recordID': serializer.toJson<String>(recordID),
      'action': serializer.toJson<String>(action),
      'detail': serializer.toJson<String?>(detail),
    };
  }

  SyncLogData copyWith({
    int? seq,
    int? at,
    String? direction,
    Value<String?> peerID = const Value.absent(),
    String? recordType,
    String? recordID,
    String? action,
    Value<String?> detail = const Value.absent(),
  }) => SyncLogData(
    seq: seq ?? this.seq,
    at: at ?? this.at,
    direction: direction ?? this.direction,
    peerID: peerID.present ? peerID.value : this.peerID,
    recordType: recordType ?? this.recordType,
    recordID: recordID ?? this.recordID,
    action: action ?? this.action,
    detail: detail.present ? detail.value : this.detail,
  );
  SyncLogData copyWithCompanion(SyncLogCompanion data) {
    return SyncLogData(
      seq: data.seq.present ? data.seq.value : this.seq,
      at: data.at.present ? data.at.value : this.at,
      direction: data.direction.present ? data.direction.value : this.direction,
      peerID: data.peerID.present ? data.peerID.value : this.peerID,
      recordType: data.recordType.present
          ? data.recordType.value
          : this.recordType,
      recordID: data.recordID.present ? data.recordID.value : this.recordID,
      action: data.action.present ? data.action.value : this.action,
      detail: data.detail.present ? data.detail.value : this.detail,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncLogData(')
          ..write('seq: $seq, ')
          ..write('at: $at, ')
          ..write('direction: $direction, ')
          ..write('peerID: $peerID, ')
          ..write('recordType: $recordType, ')
          ..write('recordID: $recordID, ')
          ..write('action: $action, ')
          ..write('detail: $detail')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    seq,
    at,
    direction,
    peerID,
    recordType,
    recordID,
    action,
    detail,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncLogData &&
          other.seq == this.seq &&
          other.at == this.at &&
          other.direction == this.direction &&
          other.peerID == this.peerID &&
          other.recordType == this.recordType &&
          other.recordID == this.recordID &&
          other.action == this.action &&
          other.detail == this.detail);
}

class SyncLogCompanion extends UpdateCompanion<SyncLogData> {
  final Value<int> seq;
  final Value<int> at;
  final Value<String> direction;
  final Value<String?> peerID;
  final Value<String> recordType;
  final Value<String> recordID;
  final Value<String> action;
  final Value<String?> detail;
  const SyncLogCompanion({
    this.seq = const Value.absent(),
    this.at = const Value.absent(),
    this.direction = const Value.absent(),
    this.peerID = const Value.absent(),
    this.recordType = const Value.absent(),
    this.recordID = const Value.absent(),
    this.action = const Value.absent(),
    this.detail = const Value.absent(),
  });
  SyncLogCompanion.insert({
    this.seq = const Value.absent(),
    required int at,
    required String direction,
    this.peerID = const Value.absent(),
    required String recordType,
    required String recordID,
    required String action,
    this.detail = const Value.absent(),
  }) : at = Value(at),
       direction = Value(direction),
       recordType = Value(recordType),
       recordID = Value(recordID),
       action = Value(action);
  static Insertable<SyncLogData> custom({
    Expression<int>? seq,
    Expression<int>? at,
    Expression<String>? direction,
    Expression<String>? peerID,
    Expression<String>? recordType,
    Expression<String>? recordID,
    Expression<String>? action,
    Expression<String>? detail,
  }) {
    return RawValuesInsertable({
      if (seq != null) 'seq': seq,
      if (at != null) 'at': at,
      if (direction != null) 'direction': direction,
      if (peerID != null) 'peerID': peerID,
      if (recordType != null) 'recordType': recordType,
      if (recordID != null) 'recordID': recordID,
      if (action != null) 'action': action,
      if (detail != null) 'detail': detail,
    });
  }

  SyncLogCompanion copyWith({
    Value<int>? seq,
    Value<int>? at,
    Value<String>? direction,
    Value<String?>? peerID,
    Value<String>? recordType,
    Value<String>? recordID,
    Value<String>? action,
    Value<String?>? detail,
  }) {
    return SyncLogCompanion(
      seq: seq ?? this.seq,
      at: at ?? this.at,
      direction: direction ?? this.direction,
      peerID: peerID ?? this.peerID,
      recordType: recordType ?? this.recordType,
      recordID: recordID ?? this.recordID,
      action: action ?? this.action,
      detail: detail ?? this.detail,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (at.present) {
      map['at'] = Variable<int>(at.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (peerID.present) {
      map['peerID'] = Variable<String>(peerID.value);
    }
    if (recordType.present) {
      map['recordType'] = Variable<String>(recordType.value);
    }
    if (recordID.present) {
      map['recordID'] = Variable<String>(recordID.value);
    }
    if (action.present) {
      map['action'] = Variable<String>(action.value);
    }
    if (detail.present) {
      map['detail'] = Variable<String>(detail.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncLogCompanion(')
          ..write('seq: $seq, ')
          ..write('at: $at, ')
          ..write('direction: $direction, ')
          ..write('peerID: $peerID, ')
          ..write('recordType: $recordType, ')
          ..write('recordID: $recordID, ')
          ..write('action: $action, ')
          ..write('detail: $detail')
          ..write(')'))
        .toString();
  }
}

class $LocalMetaTable extends LocalMeta
    with TableInfo<$LocalMetaTable, LocalMetaData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalMetaTable(this.attachedDatabase, [this._alias]);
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
  static const String $name = 'local_meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalMetaData> instance, {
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
  LocalMetaData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalMetaData(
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
  $LocalMetaTable createAlias(String alias) {
    return $LocalMetaTable(attachedDatabase, alias);
  }
}

class LocalMetaData extends DataClass implements Insertable<LocalMetaData> {
  final String key;
  final String value;
  const LocalMetaData({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  LocalMetaCompanion toCompanion(bool nullToAbsent) {
    return LocalMetaCompanion(key: Value(key), value: Value(value));
  }

  factory LocalMetaData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalMetaData(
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

  LocalMetaData copyWith({String? key, String? value}) =>
      LocalMetaData(key: key ?? this.key, value: value ?? this.value);
  LocalMetaData copyWithCompanion(LocalMetaCompanion data) {
    return LocalMetaData(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalMetaData(')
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
      (other is LocalMetaData &&
          other.key == this.key &&
          other.value == this.value);
}

class LocalMetaCompanion extends UpdateCompanion<LocalMetaData> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const LocalMetaCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalMetaCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<LocalMetaData> custom({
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

  LocalMetaCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return LocalMetaCompanion(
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
    return (StringBuffer('LocalMetaCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $TaskItemsTable taskItems = $TaskItemsTable(this);
  late final $TagsTable tags = $TagsTable(this);
  late final $ItemTagsTable itemTags = $ItemTagsTable(this);
  late final $TombstonesTable tombstones = $TombstonesTable(this);
  late final $SyncPeersTable syncPeers = $SyncPeersTable(this);
  late final $SyncLogTable syncLog = $SyncLogTable(this);
  late final $LocalMetaTable localMeta = $LocalMetaTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    taskItems,
    tags,
    itemTags,
    tombstones,
    syncPeers,
    syncLog,
    localMeta,
  ];
}

typedef $$TaskItemsTableCreateCompanionBuilder =
    TaskItemsCompanion Function({
      required String id,
      required Kind kind,
      required String title,
      Value<String?> note,
      Value<String?> parentID,
      required Status status,
      Value<int?> scheduledAt,
      Value<int?> estimatedMinutes,
      Value<int?> recurrenceDays,
      Value<String?> spawnedFromID,
      Value<int?> trashedAt,
      Value<int?> archivedAt,
      Value<String?> statusBeforeTrash,
      Value<String?> ekEventIdentifier,
      required String hlc,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$TaskItemsTableUpdateCompanionBuilder =
    TaskItemsCompanion Function({
      Value<String> id,
      Value<Kind> kind,
      Value<String> title,
      Value<String?> note,
      Value<String?> parentID,
      Value<Status> status,
      Value<int?> scheduledAt,
      Value<int?> estimatedMinutes,
      Value<int?> recurrenceDays,
      Value<String?> spawnedFromID,
      Value<int?> trashedAt,
      Value<int?> archivedAt,
      Value<String?> statusBeforeTrash,
      Value<String?> ekEventIdentifier,
      Value<String> hlc,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$TaskItemsTableFilterComposer
    extends Composer<_$AppDatabase, $TaskItemsTable> {
  $$TaskItemsTableFilterComposer({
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

  ColumnWithTypeConverterFilters<Kind, Kind, String> get kind =>
      $composableBuilder(
        column: $table.kind,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentID => $composableBuilder(
    column: $table.parentID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<Status, Status, String> get status =>
      $composableBuilder(
        column: $table.status,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<int> get scheduledAt => $composableBuilder(
    column: $table.scheduledAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get estimatedMinutes => $composableBuilder(
    column: $table.estimatedMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get recurrenceDays => $composableBuilder(
    column: $table.recurrenceDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get spawnedFromID => $composableBuilder(
    column: $table.spawnedFromID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get trashedAt => $composableBuilder(
    column: $table.trashedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get statusBeforeTrash => $composableBuilder(
    column: $table.statusBeforeTrash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ekEventIdentifier => $composableBuilder(
    column: $table.ekEventIdentifier,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hlc => $composableBuilder(
    column: $table.hlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TaskItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $TaskItemsTable> {
  $$TaskItemsTableOrderingComposer({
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

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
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

  ColumnOrderings<String> get parentID => $composableBuilder(
    column: $table.parentID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get scheduledAt => $composableBuilder(
    column: $table.scheduledAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get estimatedMinutes => $composableBuilder(
    column: $table.estimatedMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get recurrenceDays => $composableBuilder(
    column: $table.recurrenceDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get spawnedFromID => $composableBuilder(
    column: $table.spawnedFromID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get trashedAt => $composableBuilder(
    column: $table.trashedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get statusBeforeTrash => $composableBuilder(
    column: $table.statusBeforeTrash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ekEventIdentifier => $composableBuilder(
    column: $table.ekEventIdentifier,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hlc => $composableBuilder(
    column: $table.hlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TaskItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TaskItemsTable> {
  $$TaskItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Kind, String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get parentID =>
      $composableBuilder(column: $table.parentID, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Status, String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get scheduledAt => $composableBuilder(
    column: $table.scheduledAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get estimatedMinutes => $composableBuilder(
    column: $table.estimatedMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get recurrenceDays => $composableBuilder(
    column: $table.recurrenceDays,
    builder: (column) => column,
  );

  GeneratedColumn<String> get spawnedFromID => $composableBuilder(
    column: $table.spawnedFromID,
    builder: (column) => column,
  );

  GeneratedColumn<int> get trashedAt =>
      $composableBuilder(column: $table.trashedAt, builder: (column) => column);

  GeneratedColumn<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get statusBeforeTrash => $composableBuilder(
    column: $table.statusBeforeTrash,
    builder: (column) => column,
  );

  GeneratedColumn<String> get ekEventIdentifier => $composableBuilder(
    column: $table.ekEventIdentifier,
    builder: (column) => column,
  );

  GeneratedColumn<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TaskItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TaskItemsTable,
          TaskItem,
          $$TaskItemsTableFilterComposer,
          $$TaskItemsTableOrderingComposer,
          $$TaskItemsTableAnnotationComposer,
          $$TaskItemsTableCreateCompanionBuilder,
          $$TaskItemsTableUpdateCompanionBuilder,
          (TaskItem, BaseReferences<_$AppDatabase, $TaskItemsTable, TaskItem>),
          TaskItem,
          PrefetchHooks Function()
        > {
  $$TaskItemsTableTableManager(_$AppDatabase db, $TaskItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<Kind> kind = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> parentID = const Value.absent(),
                Value<Status> status = const Value.absent(),
                Value<int?> scheduledAt = const Value.absent(),
                Value<int?> estimatedMinutes = const Value.absent(),
                Value<int?> recurrenceDays = const Value.absent(),
                Value<String?> spawnedFromID = const Value.absent(),
                Value<int?> trashedAt = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                Value<String?> statusBeforeTrash = const Value.absent(),
                Value<String?> ekEventIdentifier = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskItemsCompanion(
                id: id,
                kind: kind,
                title: title,
                note: note,
                parentID: parentID,
                status: status,
                scheduledAt: scheduledAt,
                estimatedMinutes: estimatedMinutes,
                recurrenceDays: recurrenceDays,
                spawnedFromID: spawnedFromID,
                trashedAt: trashedAt,
                archivedAt: archivedAt,
                statusBeforeTrash: statusBeforeTrash,
                ekEventIdentifier: ekEventIdentifier,
                hlc: hlc,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required Kind kind,
                required String title,
                Value<String?> note = const Value.absent(),
                Value<String?> parentID = const Value.absent(),
                required Status status,
                Value<int?> scheduledAt = const Value.absent(),
                Value<int?> estimatedMinutes = const Value.absent(),
                Value<int?> recurrenceDays = const Value.absent(),
                Value<String?> spawnedFromID = const Value.absent(),
                Value<int?> trashedAt = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                Value<String?> statusBeforeTrash = const Value.absent(),
                Value<String?> ekEventIdentifier = const Value.absent(),
                required String hlc,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => TaskItemsCompanion.insert(
                id: id,
                kind: kind,
                title: title,
                note: note,
                parentID: parentID,
                status: status,
                scheduledAt: scheduledAt,
                estimatedMinutes: estimatedMinutes,
                recurrenceDays: recurrenceDays,
                spawnedFromID: spawnedFromID,
                trashedAt: trashedAt,
                archivedAt: archivedAt,
                statusBeforeTrash: statusBeforeTrash,
                ekEventIdentifier: ekEventIdentifier,
                hlc: hlc,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskItemsTable, TaskItem>(table),
                  BaseReferences<_$AppDatabase, $TaskItemsTable, TaskItem>(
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

typedef $$TaskItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TaskItemsTable,
      TaskItem,
      $$TaskItemsTableFilterComposer,
      $$TaskItemsTableOrderingComposer,
      $$TaskItemsTableAnnotationComposer,
      $$TaskItemsTableCreateCompanionBuilder,
      $$TaskItemsTableUpdateCompanionBuilder,
      (TaskItem, BaseReferences<_$AppDatabase, $TaskItemsTable, TaskItem>),
      TaskItem,
      PrefetchHooks Function()
    >;
typedef $$TagsTableCreateCompanionBuilder =
    TagsCompanion Function({
      required String id,
      required String name,
      Value<String?> parentID,
      required bool isGroup,
      Value<bool> deleted,
      required String hlc,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$TagsTableUpdateCompanionBuilder =
    TagsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String?> parentID,
      Value<bool> isGroup,
      Value<bool> deleted,
      Value<String> hlc,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$TagsTableFilterComposer extends Composer<_$AppDatabase, $TagsTable> {
  $$TagsTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentID => $composableBuilder(
    column: $table.parentID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isGroup => $composableBuilder(
    column: $table.isGroup,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hlc => $composableBuilder(
    column: $table.hlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TagsTableOrderingComposer extends Composer<_$AppDatabase, $TagsTable> {
  $$TagsTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentID => $composableBuilder(
    column: $table.parentID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isGroup => $composableBuilder(
    column: $table.isGroup,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hlc => $composableBuilder(
    column: $table.hlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TagsTable> {
  $$TagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get parentID =>
      $composableBuilder(column: $table.parentID, builder: (column) => column);

  GeneratedColumn<bool> get isGroup =>
      $composableBuilder(column: $table.isGroup, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$TagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TagsTable,
          Tag,
          $$TagsTableFilterComposer,
          $$TagsTableOrderingComposer,
          $$TagsTableAnnotationComposer,
          $$TagsTableCreateCompanionBuilder,
          $$TagsTableUpdateCompanionBuilder,
          (Tag, BaseReferences<_$AppDatabase, $TagsTable, Tag>),
          Tag,
          PrefetchHooks Function()
        > {
  $$TagsTableTableManager(_$AppDatabase db, $TagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> parentID = const Value.absent(),
                Value<bool> isGroup = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TagsCompanion(
                id: id,
                name: name,
                parentID: parentID,
                isGroup: isGroup,
                deleted: deleted,
                hlc: hlc,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String?> parentID = const Value.absent(),
                required bool isGroup,
                Value<bool> deleted = const Value.absent(),
                required String hlc,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => TagsCompanion.insert(
                id: id,
                name: name,
                parentID: parentID,
                isGroup: isGroup,
                deleted: deleted,
                hlc: hlc,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TagsTable, Tag>(table),
                  BaseReferences<_$AppDatabase, $TagsTable, Tag>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TagsTable,
      Tag,
      $$TagsTableFilterComposer,
      $$TagsTableOrderingComposer,
      $$TagsTableAnnotationComposer,
      $$TagsTableCreateCompanionBuilder,
      $$TagsTableUpdateCompanionBuilder,
      (Tag, BaseReferences<_$AppDatabase, $TagsTable, Tag>),
      Tag,
      PrefetchHooks Function()
    >;
typedef $$ItemTagsTableCreateCompanionBuilder =
    ItemTagsCompanion Function({
      required String itemID,
      required String tagID,
      required String hlc,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$ItemTagsTableUpdateCompanionBuilder =
    ItemTagsCompanion Function({
      Value<String> itemID,
      Value<String> tagID,
      Value<String> hlc,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$ItemTagsTableFilterComposer
    extends Composer<_$AppDatabase, $ItemTagsTable> {
  $$ItemTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get itemID => $composableBuilder(
    column: $table.itemID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagID => $composableBuilder(
    column: $table.tagID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hlc => $composableBuilder(
    column: $table.hlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ItemTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $ItemTagsTable> {
  $$ItemTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get itemID => $composableBuilder(
    column: $table.itemID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagID => $composableBuilder(
    column: $table.tagID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hlc => $composableBuilder(
    column: $table.hlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ItemTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ItemTagsTable> {
  $$ItemTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get itemID =>
      $composableBuilder(column: $table.itemID, builder: (column) => column);

  GeneratedColumn<String> get tagID =>
      $composableBuilder(column: $table.tagID, builder: (column) => column);

  GeneratedColumn<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ItemTagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ItemTagsTable,
          ItemTag,
          $$ItemTagsTableFilterComposer,
          $$ItemTagsTableOrderingComposer,
          $$ItemTagsTableAnnotationComposer,
          $$ItemTagsTableCreateCompanionBuilder,
          $$ItemTagsTableUpdateCompanionBuilder,
          (ItemTag, BaseReferences<_$AppDatabase, $ItemTagsTable, ItemTag>),
          ItemTag,
          PrefetchHooks Function()
        > {
  $$ItemTagsTableTableManager(_$AppDatabase db, $ItemTagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ItemTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ItemTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ItemTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> itemID = const Value.absent(),
                Value<String> tagID = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ItemTagsCompanion(
                itemID: itemID,
                tagID: tagID,
                hlc: hlc,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String itemID,
                required String tagID,
                required String hlc,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ItemTagsCompanion.insert(
                itemID: itemID,
                tagID: tagID,
                hlc: hlc,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ItemTagsTable, ItemTag>(table),
                  BaseReferences<_$AppDatabase, $ItemTagsTable, ItemTag>(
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

typedef $$ItemTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ItemTagsTable,
      ItemTag,
      $$ItemTagsTableFilterComposer,
      $$ItemTagsTableOrderingComposer,
      $$ItemTagsTableAnnotationComposer,
      $$ItemTagsTableCreateCompanionBuilder,
      $$ItemTagsTableUpdateCompanionBuilder,
      (ItemTag, BaseReferences<_$AppDatabase, $ItemTagsTable, ItemTag>),
      ItemTag,
      PrefetchHooks Function()
    >;
typedef $$TombstonesTableCreateCompanionBuilder =
    TombstonesCompanion Function({
      required String recordType,
      required String recordID,
      required String hlc,
      required int deletedAt,
      Value<int> rowid,
    });
typedef $$TombstonesTableUpdateCompanionBuilder =
    TombstonesCompanion Function({
      Value<String> recordType,
      Value<String> recordID,
      Value<String> hlc,
      Value<int> deletedAt,
      Value<int> rowid,
    });

class $$TombstonesTableFilterComposer
    extends Composer<_$AppDatabase, $TombstonesTable> {
  $$TombstonesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordID => $composableBuilder(
    column: $table.recordID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hlc => $composableBuilder(
    column: $table.hlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TombstonesTableOrderingComposer
    extends Composer<_$AppDatabase, $TombstonesTable> {
  $$TombstonesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordID => $composableBuilder(
    column: $table.recordID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hlc => $composableBuilder(
    column: $table.hlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TombstonesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TombstonesTable> {
  $$TombstonesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recordID =>
      $composableBuilder(column: $table.recordID, builder: (column) => column);

  GeneratedColumn<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$TombstonesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TombstonesTable,
          Tombstone,
          $$TombstonesTableFilterComposer,
          $$TombstonesTableOrderingComposer,
          $$TombstonesTableAnnotationComposer,
          $$TombstonesTableCreateCompanionBuilder,
          $$TombstonesTableUpdateCompanionBuilder,
          (
            Tombstone,
            BaseReferences<_$AppDatabase, $TombstonesTable, Tombstone>,
          ),
          Tombstone,
          PrefetchHooks Function()
        > {
  $$TombstonesTableTableManager(_$AppDatabase db, $TombstonesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TombstonesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TombstonesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TombstonesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> recordType = const Value.absent(),
                Value<String> recordID = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<int> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TombstonesCompanion(
                recordType: recordType,
                recordID: recordID,
                hlc: hlc,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String recordType,
                required String recordID,
                required String hlc,
                required int deletedAt,
                Value<int> rowid = const Value.absent(),
              }) => TombstonesCompanion.insert(
                recordType: recordType,
                recordID: recordID,
                hlc: hlc,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TombstonesTable, Tombstone>(table),
                  BaseReferences<_$AppDatabase, $TombstonesTable, Tombstone>(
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

typedef $$TombstonesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TombstonesTable,
      Tombstone,
      $$TombstonesTableFilterComposer,
      $$TombstonesTableOrderingComposer,
      $$TombstonesTableAnnotationComposer,
      $$TombstonesTableCreateCompanionBuilder,
      $$TombstonesTableUpdateCompanionBuilder,
      (Tombstone, BaseReferences<_$AppDatabase, $TombstonesTable, Tombstone>),
      Tombstone,
      PrefetchHooks Function()
    >;
typedef $$SyncPeersTableCreateCompanionBuilder =
    SyncPeersCompanion Function({
      required String peerID,
      Value<String?> displayName,
      Value<String?> platform,
      Value<String?> lastSyncHLC,
      Value<int?> lastSyncAt,
      Value<int> rowid,
    });
typedef $$SyncPeersTableUpdateCompanionBuilder =
    SyncPeersCompanion Function({
      Value<String> peerID,
      Value<String?> displayName,
      Value<String?> platform,
      Value<String?> lastSyncHLC,
      Value<int?> lastSyncAt,
      Value<int> rowid,
    });

class $$SyncPeersTableFilterComposer
    extends Composer<_$AppDatabase, $SyncPeersTable> {
  $$SyncPeersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get peerID => $composableBuilder(
    column: $table.peerID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSyncHLC => $composableBuilder(
    column: $table.lastSyncHLC,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncPeersTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncPeersTable> {
  $$SyncPeersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get peerID => $composableBuilder(
    column: $table.peerID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSyncHLC => $composableBuilder(
    column: $table.lastSyncHLC,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncPeersTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncPeersTable> {
  $$SyncPeersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get peerID =>
      $composableBuilder(column: $table.peerID, builder: (column) => column);

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get platform =>
      $composableBuilder(column: $table.platform, builder: (column) => column);

  GeneratedColumn<String> get lastSyncHLC => $composableBuilder(
    column: $table.lastSyncHLC,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastSyncAt => $composableBuilder(
    column: $table.lastSyncAt,
    builder: (column) => column,
  );
}

class $$SyncPeersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncPeersTable,
          SyncPeer,
          $$SyncPeersTableFilterComposer,
          $$SyncPeersTableOrderingComposer,
          $$SyncPeersTableAnnotationComposer,
          $$SyncPeersTableCreateCompanionBuilder,
          $$SyncPeersTableUpdateCompanionBuilder,
          (SyncPeer, BaseReferences<_$AppDatabase, $SyncPeersTable, SyncPeer>),
          SyncPeer,
          PrefetchHooks Function()
        > {
  $$SyncPeersTableTableManager(_$AppDatabase db, $SyncPeersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncPeersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncPeersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncPeersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> peerID = const Value.absent(),
                Value<String?> displayName = const Value.absent(),
                Value<String?> platform = const Value.absent(),
                Value<String?> lastSyncHLC = const Value.absent(),
                Value<int?> lastSyncAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncPeersCompanion(
                peerID: peerID,
                displayName: displayName,
                platform: platform,
                lastSyncHLC: lastSyncHLC,
                lastSyncAt: lastSyncAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String peerID,
                Value<String?> displayName = const Value.absent(),
                Value<String?> platform = const Value.absent(),
                Value<String?> lastSyncHLC = const Value.absent(),
                Value<int?> lastSyncAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncPeersCompanion.insert(
                peerID: peerID,
                displayName: displayName,
                platform: platform,
                lastSyncHLC: lastSyncHLC,
                lastSyncAt: lastSyncAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncPeersTable, SyncPeer>(table),
                  BaseReferences<_$AppDatabase, $SyncPeersTable, SyncPeer>(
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

typedef $$SyncPeersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncPeersTable,
      SyncPeer,
      $$SyncPeersTableFilterComposer,
      $$SyncPeersTableOrderingComposer,
      $$SyncPeersTableAnnotationComposer,
      $$SyncPeersTableCreateCompanionBuilder,
      $$SyncPeersTableUpdateCompanionBuilder,
      (SyncPeer, BaseReferences<_$AppDatabase, $SyncPeersTable, SyncPeer>),
      SyncPeer,
      PrefetchHooks Function()
    >;
typedef $$SyncLogTableCreateCompanionBuilder =
    SyncLogCompanion Function({
      Value<int> seq,
      required int at,
      required String direction,
      Value<String?> peerID,
      required String recordType,
      required String recordID,
      required String action,
      Value<String?> detail,
    });
typedef $$SyncLogTableUpdateCompanionBuilder =
    SyncLogCompanion Function({
      Value<int> seq,
      Value<int> at,
      Value<String> direction,
      Value<String?> peerID,
      Value<String> recordType,
      Value<String> recordID,
      Value<String> action,
      Value<String?> detail,
    });

class $$SyncLogTableFilterComposer
    extends Composer<_$AppDatabase, $SyncLogTable> {
  $$SyncLogTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get direction => $composableBuilder(
    column: $table.direction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get peerID => $composableBuilder(
    column: $table.peerID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordID => $composableBuilder(
    column: $table.recordID,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get action => $composableBuilder(
    column: $table.action,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get detail => $composableBuilder(
    column: $table.detail,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncLogTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncLogTable> {
  $$SyncLogTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get direction => $composableBuilder(
    column: $table.direction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get peerID => $composableBuilder(
    column: $table.peerID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordID => $composableBuilder(
    column: $table.recordID,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get action => $composableBuilder(
    column: $table.action,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get detail => $composableBuilder(
    column: $table.detail,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncLogTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncLogTable> {
  $$SyncLogTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<int> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<String> get peerID =>
      $composableBuilder(column: $table.peerID, builder: (column) => column);

  GeneratedColumn<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recordID =>
      $composableBuilder(column: $table.recordID, builder: (column) => column);

  GeneratedColumn<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => column);

  GeneratedColumn<String> get detail =>
      $composableBuilder(column: $table.detail, builder: (column) => column);
}

class $$SyncLogTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncLogTable,
          SyncLogData,
          $$SyncLogTableFilterComposer,
          $$SyncLogTableOrderingComposer,
          $$SyncLogTableAnnotationComposer,
          $$SyncLogTableCreateCompanionBuilder,
          $$SyncLogTableUpdateCompanionBuilder,
          (
            SyncLogData,
            BaseReferences<_$AppDatabase, $SyncLogTable, SyncLogData>,
          ),
          SyncLogData,
          PrefetchHooks Function()
        > {
  $$SyncLogTableTableManager(_$AppDatabase db, $SyncLogTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncLogTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncLogTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncLogTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> seq = const Value.absent(),
                Value<int> at = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<String?> peerID = const Value.absent(),
                Value<String> recordType = const Value.absent(),
                Value<String> recordID = const Value.absent(),
                Value<String> action = const Value.absent(),
                Value<String?> detail = const Value.absent(),
              }) => SyncLogCompanion(
                seq: seq,
                at: at,
                direction: direction,
                peerID: peerID,
                recordType: recordType,
                recordID: recordID,
                action: action,
                detail: detail,
              ),
          createCompanionCallback:
              ({
                Value<int> seq = const Value.absent(),
                required int at,
                required String direction,
                Value<String?> peerID = const Value.absent(),
                required String recordType,
                required String recordID,
                required String action,
                Value<String?> detail = const Value.absent(),
              }) => SyncLogCompanion.insert(
                seq: seq,
                at: at,
                direction: direction,
                peerID: peerID,
                recordType: recordType,
                recordID: recordID,
                action: action,
                detail: detail,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncLogTable, SyncLogData>(table),
                  BaseReferences<_$AppDatabase, $SyncLogTable, SyncLogData>(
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

typedef $$SyncLogTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncLogTable,
      SyncLogData,
      $$SyncLogTableFilterComposer,
      $$SyncLogTableOrderingComposer,
      $$SyncLogTableAnnotationComposer,
      $$SyncLogTableCreateCompanionBuilder,
      $$SyncLogTableUpdateCompanionBuilder,
      (SyncLogData, BaseReferences<_$AppDatabase, $SyncLogTable, SyncLogData>),
      SyncLogData,
      PrefetchHooks Function()
    >;
typedef $$LocalMetaTableCreateCompanionBuilder =
    LocalMetaCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$LocalMetaTableUpdateCompanionBuilder =
    LocalMetaCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$LocalMetaTableFilterComposer
    extends Composer<_$AppDatabase, $LocalMetaTable> {
  $$LocalMetaTableFilterComposer({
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

class $$LocalMetaTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalMetaTable> {
  $$LocalMetaTableOrderingComposer({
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

class $$LocalMetaTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalMetaTable> {
  $$LocalMetaTableAnnotationComposer({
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

class $$LocalMetaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalMetaTable,
          LocalMetaData,
          $$LocalMetaTableFilterComposer,
          $$LocalMetaTableOrderingComposer,
          $$LocalMetaTableAnnotationComposer,
          $$LocalMetaTableCreateCompanionBuilder,
          $$LocalMetaTableUpdateCompanionBuilder,
          (
            LocalMetaData,
            BaseReferences<_$AppDatabase, $LocalMetaTable, LocalMetaData>,
          ),
          LocalMetaData,
          PrefetchHooks Function()
        > {
  $$LocalMetaTableTableManager(_$AppDatabase db, $LocalMetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalMetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalMetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalMetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalMetaCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => LocalMetaCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalMetaTable, LocalMetaData>(table),
                  BaseReferences<_$AppDatabase, $LocalMetaTable, LocalMetaData>(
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

typedef $$LocalMetaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalMetaTable,
      LocalMetaData,
      $$LocalMetaTableFilterComposer,
      $$LocalMetaTableOrderingComposer,
      $$LocalMetaTableAnnotationComposer,
      $$LocalMetaTableCreateCompanionBuilder,
      $$LocalMetaTableUpdateCompanionBuilder,
      (
        LocalMetaData,
        BaseReferences<_$AppDatabase, $LocalMetaTable, LocalMetaData>,
      ),
      LocalMetaData,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$TaskItemsTableTableManager get taskItems =>
      $$TaskItemsTableTableManager(_db, _db.taskItems);
  $$TagsTableTableManager get tags => $$TagsTableTableManager(_db, _db.tags);
  $$ItemTagsTableTableManager get itemTags =>
      $$ItemTagsTableTableManager(_db, _db.itemTags);
  $$TombstonesTableTableManager get tombstones =>
      $$TombstonesTableTableManager(_db, _db.tombstones);
  $$SyncPeersTableTableManager get syncPeers =>
      $$SyncPeersTableTableManager(_db, _db.syncPeers);
  $$SyncLogTableTableManager get syncLog =>
      $$SyncLogTableTableManager(_db, _db.syncLog);
  $$LocalMetaTableTableManager get localMeta =>
      $$LocalMetaTableTableManager(_db, _db.localMeta);
}
