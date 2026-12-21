import 'dart:async';

import '../domain/repositories/visit_repository.dart';
import '../domain/sync_status.dart';
import '../domain/visit.dart';
import 'local/visits_local_data_source.dart';

class SqfliteVisitRepository implements VisitRepository {
  const SqfliteVisitRepository(this.local);

  final VisitsLocalDataSource local;

  @override
  Stream<List<Visit>> watchTodayVisits(DateTime now) {
    late final StreamController<List<Visit>> controller;
    StreamSubscription<void>? subscription;
    var querying = false;
    var dirty = false;

    Future<void> refresh() async {
      dirty = true;
      if (querying) return;
      querying = true;
      do {
        dirty = false;
        try {
          final visits = await local.getToday(now);
          if (!controller.isClosed) controller.add(visits);
        } catch (error, stackTrace) {
          if (!controller.isClosed) controller.addError(error, stackTrace);
        }
      } while (dirty && !controller.isClosed);
      querying = false;
    }

    controller = StreamController<List<Visit>>(
      onListen: () {
        subscription = local.changes.listen((_) => unawaited(refresh()));
        unawaited(refresh());
      },
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<Visit?> getById(String id) => local.getById(id);

  @override
  Future<List<Visit>> getTodayVisits(DateTime now) => local.getToday(now);

  @override
  Future<void> save(Visit visit) {
    if (visit.syncStatus != SyncStatus.pending || visit.retryCount != 0) {
      throw ArgumentError('A new visit must be pending with zero retries');
    }
    return local.insert(_normalized(visit));
  }

  @override
  Future<void> update(Visit visit) => local.update(_normalized(visit));

  @override
  Future<List<Visit>> dueForSync(
    DateTime now, {
    bool includeFailedEarly = false,
  }) => local.dueForSync(now, includeFailedEarly: includeFailedEarly);

  @override
  Future<void> updateSyncMetadata(
    String id, {
    required SyncStatus syncStatus,
    required int retryCount,
    required DateTime updatedAt,
    DateTime? lastSyncAttemptAt,
    DateTime? nextRetryAt,
    DateTime? syncedAt,
    String? lastError,
  }) => local.updateSyncMetadata(
    id,
    syncStatus: syncStatus,
    retryCount: retryCount,
    updatedAt: updatedAt,
    lastSyncAttemptAt: lastSyncAttemptAt,
    nextRetryAt: nextRetryAt,
    syncedAt: syncedAt,
    lastError: lastError,
  );

  @override
  Future<void> resetSyncing() async {
    await local.resetSyncing();
  }

  Visit _normalized(Visit visit) {
    final shopName = visit.shopName.trim();
    if (shopName.isEmpty) throw ArgumentError.value(visit.shopName, 'shopName');
    final note = visit.note?.trim();
    if (visit.retryCount < 0) {
      throw ArgumentError.value(visit.retryCount, 'retryCount');
    }
    return visit.copyWith(
      shopName: shopName,
      note: note == null || note.isEmpty ? null : note,
    );
  }
}
