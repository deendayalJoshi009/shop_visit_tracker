import 'package:drift/drift.dart' show Value;

import '../domain/sync_status.dart';
import '../domain/visit.dart' as domain;
import '../domain/visit_outcome.dart';
import 'local/app_database.dart';
import 'local/visits_dao.dart';

/// Persistence boundary used by the cubits and sync service.
abstract class VisitRepository {
  Stream<List<domain.Visit>> watchTodayVisits(DateTime now);
  Future<void> save(domain.Visit visit);
  Future<List<domain.Visit>> dueForSync(DateTime now, {bool includeFailedEarly = false});
  Future<void> update(domain.Visit visit);
  Future<void> resetSyncing();
}

/// Drift implementation of [VisitRepository].
class DriftVisitRepository implements VisitRepository {
  const DriftVisitRepository(this.dao);

  final VisitsDao dao;

  @override
  Stream<List<domain.Visit>> watchTodayVisits(DateTime now) =>
      dao.watchToday(now).map((rows) => rows.map(_toDomain).toList());

  @override
  Future<List<domain.Visit>> dueForSync(DateTime now, {bool includeFailedEarly = false}) async =>
      (await dao.dueForSync(now, includeFailedEarly: includeFailedEarly))
          .map(_toDomain)
          .toList();

  @override
  Future<void> save(domain.Visit visit) async {
    await dao.insert(_toCompanion(visit));
  }

  @override
  Future<void> update(domain.Visit visit) async {
    await dao.update(_toRow(visit));
  }

  @override
  Future<void> resetSyncing() async {
    await dao.resetSyncing();
  }

  domain.Visit _toDomain(Visit row) => domain.Visit(
    id: row.id,
    shopName: row.shopName,
    outcome: VisitOutcome.values.byName(row.outcome),
    note: row.note,
    createdAt: row.createdAt,
    syncStatus: SyncStatus.values.byName(row.syncStatus),
    attemptCount: row.attemptCount,
    lastAttemptAt: row.lastAttemptAt,
    nextRetryAt: row.nextRetryAt,
    lastError: row.lastError,
    syncedAt: row.syncedAt,
  );

  Visit _toRow(domain.Visit visit) => Visit(
    id: visit.id,
    shopName: visit.shopName,
    outcome: visit.outcome.name,
    note: visit.note,
    createdAt: visit.createdAt,
    syncStatus: visit.syncStatus.name,
    attemptCount: visit.attemptCount,
    lastAttemptAt: visit.lastAttemptAt,
    nextRetryAt: visit.nextRetryAt,
    lastError: visit.lastError,
    syncedAt: visit.syncedAt,
  );

  VisitsCompanion _toCompanion(domain.Visit visit) => VisitsCompanion.insert(
    id: visit.id,
    shopName: visit.shopName,
    outcome: visit.outcome.name,
    createdAt: visit.createdAt,
    syncStatus: visit.syncStatus.name,
    note: Value(visit.note),
    attemptCount: Value(visit.attemptCount),
    lastAttemptAt: Value(visit.lastAttemptAt),
    nextRetryAt: Value(visit.nextRetryAt),
    lastError: Value(visit.lastError),
    syncedAt: Value(visit.syncedAt),
  );
}
