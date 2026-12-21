import '../visit.dart';
import '../sync_status.dart';

/// Persistence operations needed by the visit feature.
abstract class VisitRepository {
  Stream<List<Visit>> watchTodayVisits(DateTime now);
  Future<void> save(Visit visit);
  Future<Visit?> getById(String id);
  Future<List<Visit>> getTodayVisits(DateTime now);
  Future<List<Visit>> dueForSync(
    DateTime now, {
    bool includeFailedEarly = false,
  });
  Future<void> update(Visit visit);
  Future<void> updateSyncMetadata(
    String id, {
    required SyncStatus syncStatus,
    required int retryCount,
    required DateTime updatedAt,
    DateTime? lastSyncAttemptAt,
    DateTime? nextRetryAt,
    DateTime? syncedAt,
    String? lastError,
  });
  Future<void> resetSyncing();
}
