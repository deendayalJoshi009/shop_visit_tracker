import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math';

import '../../../core/network/connectivity_service.dart';
import '../data/remote/visit_remote_api.dart';
import '../domain/repositories/visit_repository.dart';
import '../domain/sync_status.dart';
import '../domain/visit.dart';
import 'sync_scheduler.dart';

/// Processes the SQLite queue while the application is active.
class VisitSyncEngine {
  VisitSyncEngine({
    required this.repository,
    required this.remote,
    required this.connectivity,
    DateTime Function()? clock,
    SyncScheduler? scheduler,
    this.reportBackgroundError,
    this.requestTimeout = const Duration(seconds: 10),
  }) : clock = clock ?? DateTime.now,
       scheduler = scheduler ?? const TimerSyncScheduler();

  final VisitRepository repository;
  final VisitRemoteApi remote;
  final ConnectivityService connectivity;
  final DateTime Function() clock;
  final SyncScheduler scheduler;
  final Duration requestTimeout;
  final void Function(Object error, StackTrace stackTrace)?
  reportBackgroundError;

  StreamSubscription<bool>? _connectivitySubscription;
  ScheduledSync? _retryTimer;
  Future<void>? _startup;
  Future<void>? _worker;
  bool _requested = false;
  bool _includeFailedEarly = false;
  bool _disposed = false;

  static Duration retryDelay(int retryCount) {
    const seconds = [2, 4, 8, 16, 32, 60];
    return Duration(seconds: seconds[(retryCount - 1).clamp(0, 5)]);
  }

  Future<void> start() => _startup ??= _initialize();

  Future<void> _initialize() async {
    await repository.resetSyncing();
    if (_disposed) return;
    _connectivitySubscription = connectivity.changes.listen((available) {
      if (available) {
        _requestInBackground();
      } else {
        _retryTimer?.cancel();
        _retryTimer = null;
      }
    }, onError: _reportError);
    await requestSync();
  }

  /// Future UI code should use this to persist and trigger a new visit.
  Future<void> saveVisit(Visit visit) async {
    await repository.save(visit);
    _requestInBackground();
  }

  void _requestInBackground() {
    unawaited(requestSync().then<void>((_) {}, onError: _reportError));
  }

  void _reportError(Object error, StackTrace stackTrace) {
    final reporter = reportBackgroundError;
    if (reporter != null) {
      reporter(error, stackTrace);
    } else {
      developer.log(
        'Background visit sync failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> onForegroundResume() => requestSync();

  /// A manual retry bypasses the scheduled delay for failed visits.
  Future<void> retryNow() => requestSync(includeFailedEarly: true);

  Future<void> requestSync({bool includeFailedEarly = false}) {
    if (_disposed) return Future.value();
    _requested = true;
    _includeFailedEarly |= includeFailedEarly;
    return _worker ??= _drain().whenComplete(() {
      _worker = null;
      if (_requested && !_disposed) _requestInBackground();
    });
  }

  Future<void> _drain() async {
    while (_requested && !_disposed) {
      _requested = false;
      final includeFailedEarly = _includeFailedEarly;
      _includeFailedEarly = false;
      if (!await connectivity.isAvailable) {
        _retryTimer?.cancel();
        _retryTimer = null;
        continue;
      }
      final due = await repository.dueForSync(
        clock(),
        includeFailedEarly: includeFailedEarly,
      );
      for (final visit in due) {
        if (_disposed || !await connectivity.isAvailable) break;
        await _upload(visit);
      }
    }
    if (!_disposed) await _scheduleNextRetry();
  }

  Future<void> _upload(Visit visit) async {
    final attemptAt = clock();
    await repository.updateSyncMetadata(
      visit.id,
      syncStatus: SyncStatus.syncing,
      retryCount: visit.retryCount,
      updatedAt: attemptAt,
      lastSyncAttemptAt: attemptAt,
    );
    if (_disposed) return;
    try {
      await remote.upload(visit).timeout(requestTimeout);
    } catch (error) {
      if (_disposed) return;
      final retryCount = visit.retryCount + 1;
      final failedAt = clock();
      await repository.updateSyncMetadata(
        visit.id,
        syncStatus: SyncStatus.failed,
        retryCount: retryCount,
        updatedAt: failedAt,
        lastSyncAttemptAt: attemptAt,
        nextRetryAt: failedAt.add(retryDelay(retryCount)),
        lastError: error.toString(),
      );
      return;
    }
    if (_disposed) return;
    final syncedAt = clock();
    await repository.updateSyncMetadata(
      visit.id,
      syncStatus: SyncStatus.synced,
      retryCount: visit.retryCount,
      updatedAt: syncedAt,
      lastSyncAttemptAt: attemptAt,
      syncedAt: syncedAt,
    );
  }

  Future<void> _scheduleNextRetry() async {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (!await connectivity.isAvailable || _disposed) return;
    final now = clock();
    final visits = await repository.dueForSync(now, includeFailedEarly: true);
    DateTime? earliest;
    for (final visit in visits) {
      if (visit.syncStatus != SyncStatus.failed || visit.nextRetryAt == null) {
        continue;
      }
      if (earliest == null || visit.nextRetryAt!.isBefore(earliest)) {
        earliest = visit.nextRetryAt;
      }
    }
    if (earliest == null || _disposed) return;
    final delay = Duration(
      milliseconds: max(0, earliest.difference(now).inMilliseconds),
    );
    _retryTimer = scheduler.schedule(delay, _requestInBackground);
  }

  Future<void> dispose() async {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    try {
      await _connectivitySubscription?.cancel();
      await _worker;
    } catch (error, stackTrace) {
      _reportError(error, stackTrace);
    }
  }
}
