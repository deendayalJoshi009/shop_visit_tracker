import '../visit.dart';

/// Persistence operations needed by the visit feature.
abstract class VisitRepository {
  Stream<List<Visit>> watchTodayVisits(DateTime now);
  Future<void> save(Visit visit);
  Future<List<Visit>> dueForSync(
    DateTime now, {
    bool includeFailedEarly = false,
  });
  Future<void> update(Visit visit);
  Future<void> resetSyncing();
}
