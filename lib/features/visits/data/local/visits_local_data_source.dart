import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../../domain/sync_status.dart';
import '../../domain/visit.dart';
import '../../domain/visit_outcome.dart';

/// SQL operations for visits. The visits table is also the durable sync queue.
class VisitsLocalDataSource {
  VisitsLocalDataSource(this.database);

  final Database database;
  final _changes = StreamController<void>.broadcast();

  Stream<void> get changes => _changes.stream;

  Future<void> close() => _changes.close();

  Future<void> insert(Visit visit) async {
    await database.insert(
      'visits',
      _toRow(visit),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    _changes.add(null);
  }

  Future<Visit?> getById(String id) async {
    final rows = await database.query(
      'visits',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.single);
  }

  Future<List<Visit>> getToday(DateTime now) async {
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    final rows = await database.query(
      'visits',
      where: 'created_at >= ? AND created_at < ?',
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<List<Visit>> dueForSync(
    DateTime now, {
    bool includeFailedEarly = false,
  }) async {
    final rows = await database.query(
      'visits',
      where: includeFailedEarly
          ? "sync_status IN ('pending', 'failed')"
          : "sync_status = 'pending' OR "
                "(sync_status = 'failed' AND "
                '(next_retry_at IS NULL OR next_retry_at <= ?))',
      whereArgs: includeFailedEarly ? null : [now.millisecondsSinceEpoch],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<void> update(Visit visit) async {
    final count = await database.update(
      'visits',
      _toRow(visit),
      where: 'id = ?',
      whereArgs: [visit.id],
    );
    if (count == 0) throw StateError('Visit not found: ${visit.id}');
    _changes.add(null);
  }

  Future<void> updateSyncMetadata(
    String id, {
    required SyncStatus syncStatus,
    required int retryCount,
    required DateTime updatedAt,
    DateTime? lastSyncAttemptAt,
    DateTime? nextRetryAt,
    DateTime? syncedAt,
    String? lastError,
  }) async {
    if (retryCount < 0) throw ArgumentError.value(retryCount, 'retryCount');
    final count = await database.update(
      'visits',
      {
        'sync_status': syncStatus.name,
        'retry_count': retryCount,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'last_sync_attempt_at': lastSyncAttemptAt?.millisecondsSinceEpoch,
        'next_retry_at': nextRetryAt?.millisecondsSinceEpoch,
        'synced_at': syncedAt?.millisecondsSinceEpoch,
        'last_error': lastError,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Visit not found: $id');
    _changes.add(null);
  }

  Future<int> resetSyncing() async {
    final count = await database.update(
      'visits',
      {'sync_status': SyncStatus.pending.name, 'next_retry_at': null},
      where: 'sync_status = ?',
      whereArgs: [SyncStatus.syncing.name],
    );
    if (count > 0) _changes.add(null);
    return count;
  }

  Map<String, Object?> _toRow(Visit visit) => {
    'id': visit.id,
    'shop_name': visit.shopName,
    'outcome': visit.outcome.name,
    'note': visit.note,
    'created_at': visit.createdAt.millisecondsSinceEpoch,
    'updated_at': visit.updatedAt.millisecondsSinceEpoch,
    'sync_status': visit.syncStatus.name,
    'retry_count': visit.retryCount,
    'last_sync_attempt_at': visit.lastSyncAttemptAt?.millisecondsSinceEpoch,
    'next_retry_at': visit.nextRetryAt?.millisecondsSinceEpoch,
    'synced_at': visit.syncedAt?.millisecondsSinceEpoch,
    'last_error': visit.lastError,
  };

  Visit _fromRow(Map<String, Object?> row) => Visit(
    id: row['id'] as String,
    shopName: row['shop_name'] as String,
    outcome: VisitOutcome.values.byName(row['outcome'] as String),
    note: row['note'] as String?,
    createdAt: _time(row['created_at'])!,
    updatedAt: _time(row['updated_at'])!,
    syncStatus: SyncStatus.values.byName(row['sync_status'] as String),
    retryCount: row['retry_count'] as int,
    lastSyncAttemptAt: _time(row['last_sync_attempt_at']),
    nextRetryAt: _time(row['next_retry_at']),
    syncedAt: _time(row['synced_at']),
    lastError: row['last_error'] as String?,
  );

  DateTime? _time(Object? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(value as int, isUtc: true);
}
