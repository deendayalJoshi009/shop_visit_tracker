import 'package:drift/drift.dart';

import '../../domain/sync_status.dart';
import 'app_database.dart';

/// Queries and updates for visits stored on the device.
class VisitsDao {
  const VisitsDao(this.database);

  final AppDatabase database;

  Stream<List<Visit>> watchToday(DateTime now) {
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    return (database.select(database.visits)
          ..where((v) => v.createdAt.isBiggerOrEqualValue(start) &
              v.createdAt.isSmallerThanValue(end))
          ..orderBy([(v) => OrderingTerm.desc(v.createdAt)]))
        .watch();
  }

  Future<List<Visit>> dueForSync(DateTime now, {bool includeFailedEarly = false}) {
    return (database.select(database.visits)
          ..where((v) => v.syncStatus.equals(SyncStatus.pending.name) |
              (v.syncStatus.equals(SyncStatus.failed.name) &
                  (includeFailedEarly
                      ? const Constant(true)
                      : v.nextRetryAt.isNull() |
                          v.nextRetryAt.isSmallerOrEqualValue(now))))
          ..orderBy([(v) => OrderingTerm.asc(v.createdAt)]))
        .get();
  }

  Future<int> insert(VisitsCompanion visit) =>
      database.into(database.visits).insert(visit);

  Future<bool> update(Visit visit) => database.update(database.visits).replace(visit);

  Future<int> resetSyncing() => (database.update(database.visits)
        ..where((v) => v.syncStatus.equals(SyncStatus.syncing.name)))
      .write(VisitsCompanion(syncStatus: Value(SyncStatus.pending.name)));
}
