import '../../domain/visit.dart';

abstract class VisitRemoteApi {
  /// The visit ID is the idempotency key.
  Future<void> upload(Visit visit);
}

class TemporaryRemoteException implements Exception {
  const TemporaryRemoteException();

  @override
  String toString() => 'Temporary remote failure';
}

/// An in-process stand-in for a server. Failures are predictable per visit ID.
class FakeVisitRemoteApi implements VisitRemoteApi {
  FakeVisitRemoteApi({
    this.latency = Duration.zero,
    this.failuresBeforeSuccess = 0,
    this.failuresById = const {},
  }) : assert(failuresBeforeSuccess >= 0);

  final Duration latency;
  final int failuresBeforeSuccess;
  final Map<String, int> failuresById;
  final Map<String, int> _attempts = {};
  final Map<String, Visit> _records = {};
  int _queuedFailures = 0;

  Map<String, Visit> get records => Map.unmodifiable(_records);
  int attemptsFor(String id) => _attempts[id] ?? 0;

  /// Used by the debug menu to exercise visible failure and retry states.
  void failNextRequests(int count) {
    if (count < 0) throw ArgumentError.value(count, 'count');
    _queuedFailures += count;
  }

  @override
  Future<void> upload(Visit visit) async {
    _attempts.update(visit.id, (count) => count + 1, ifAbsent: () => 1);
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (_records.containsKey(visit.id)) return;
    if (_queuedFailures > 0) {
      _queuedFailures--;
      throw const TemporaryRemoteException();
    }
    if (_attempts[visit.id]! <=
        (failuresById[visit.id] ?? failuresBeforeSuccess)) {
      throw const TemporaryRemoteException();
    }
    _records[visit.id] = visit;
  }
}
