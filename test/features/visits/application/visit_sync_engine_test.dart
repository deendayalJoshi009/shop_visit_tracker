import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:shop_visit_tracker/core/database/app_database.dart';
import 'package:shop_visit_tracker/core/network/connectivity_service.dart';
import 'package:shop_visit_tracker/features/visits/application/sync_scheduler.dart';
import 'package:shop_visit_tracker/features/visits/application/visit_sync_engine.dart';
import 'package:shop_visit_tracker/features/visits/data/local/visits_local_data_source.dart';
import 'package:shop_visit_tracker/features/visits/data/remote/visit_remote_api.dart';
import 'package:shop_visit_tracker/features/visits/data/sqflite_visit_repository.dart';
import 'package:shop_visit_tracker/features/visits/domain/sync_status.dart';
import 'package:shop_visit_tracker/features/visits/domain/visit.dart';
import 'package:shop_visit_tracker/features/visits/domain/visit_outcome.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class TestConnectivity implements ConnectivityService {
  TestConnectivity(this.online);

  bool online;
  final controller = StreamController<bool>.broadcast();

  void setOnline(bool value) {
    online = value;
    controller.add(value);
  }

  @override
  Future<bool> get isAvailable async => online;

  @override
  Stream<bool> get changes => controller.stream;

  @override
  Future<void> dispose() => controller.close();
}

class TestClock {
  TestClock(this.now);
  DateTime now;
  DateTime call() => now;
}

class TestScheduler implements SyncScheduler {
  TestScheduler(this.clock);

  final TestClock clock;
  final List<TestSchedule> tasks = [];

  @override
  ScheduledSync schedule(Duration delay, void Function() callback) {
    final task = TestSchedule(clock.now.add(delay), callback);
    tasks.add(task);
    return task;
  }

  void advance(Duration duration) {
    clock.now = clock.now.add(duration);
    for (final task in List<TestSchedule>.of(tasks)) {
      if (!task.cancelled && !task.due.isAfter(clock.now)) {
        task.cancelled = true;
        task.callback();
      }
    }
  }
}

class TestSchedule implements ScheduledSync {
  TestSchedule(this.due, this.callback);
  final DateTime due;
  final void Function() callback;
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
}

class BlockingRemote implements VisitRemoteApi {
  final gate = Completer<void>();
  int attempts = 0;
  @override
  Future<void> upload(Visit visit) async {
    attempts++;
    await gate.future;
  }
}

class FaultingRepository extends SqfliteVisitRepository {
  FaultingRepository(super.local);

  bool failNextQuery = false;
  Completer<void>? queryGate;

  @override
  Future<List<Visit>> dueForSync(
    DateTime now, {
    bool includeFailedEarly = false,
  }) async {
    if (failNextQuery) {
      failNextQuery = false;
      if (queryGate case final gate?) await gate.future;
      throw StateError('Queue query failed');
    }
    return await super.dueForSync(now, includeFailedEarly: includeFailedEarly);
  }
}

void main() {
  sqfliteFfiInit();

  late Directory directory;
  late AppDatabase database;
  late VisitsLocalDataSource local;
  late SqfliteVisitRepository repository;
  late TestConnectivity connectivity;
  late TestClock clock;
  late TestScheduler scheduler;
  VisitSyncEngine? engine;
  late FakeVisitRemoteApi remote;

  Visit visit(int number, {DateTime? createdAt}) => Visit(
    id: '00000000-0000-4000-8000-${number.toString().padLeft(12, '0')}',
    shopName: 'Shop $number',
    outcome: VisitOutcome.orderPlaced,
    note: 'Note $number',
    createdAt: createdAt ?? clock.now,
    updatedAt: createdAt ?? clock.now,
    syncStatus: SyncStatus.pending,
  );

  Future<VisitSyncEngine> start({
    VisitRemoteApi? api,
    Duration? timeout,
  }) async {
    final created = VisitSyncEngine(
      repository: repository,
      remote: api ?? remote,
      connectivity: connectivity,
      clock: clock.call,
      scheduler: scheduler,
      requestTimeout: timeout ?? const Duration(seconds: 10),
    );
    engine = created;
    await created.start();
    return created;
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('shop_sync_test_');
    database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      databasePath: path.join(directory.path, 'visits.db'),
    );
    local = VisitsLocalDataSource(database.database);
    repository = SqfliteVisitRepository(local);
    connectivity = TestConnectivity(true);
    clock = TestClock(DateTime.utc(2026, 12, 21, 12));
    scheduler = TestScheduler(clock);
    remote = FakeVisitRemoteApi();
    engine = null;
  });

  tearDown(() async {
    await engine?.dispose();
    await connectivity.dispose();
    await local.close();
    await database.close();
    await directory.delete(recursive: true);
  });

  test(
    'successful sync persists synced status and is idempotent remotely',
    () async {
      final worker = await start();
      final entry = visit(1);
      await worker.saveVisit(entry);
      await worker.requestSync();
      final stored = (await repository.getById(entry.id))!;
      expect(stored.syncStatus, SyncStatus.synced);
      expect(stored.syncedAt, clock.now);
      expect(stored.nextRetryAt, isNull);
      expect(stored.lastError, isNull);
      expect(remote.records, hasLength(1));
      await remote.upload(entry);
      expect(remote.records, hasLength(1));
    },
  );

  test(
    'failure preserves visit and another eligible visit still syncs',
    () async {
      final first = visit(1);
      final second = visit(2);
      remote = FakeVisitRemoteApi(failuresById: {first.id: 1});
      await repository.save(first);
      await repository.save(second);
      await start();
      expect((await repository.getById(first.id))!.shopName, first.shopName);
      expect(
        (await repository.getById(first.id))!.syncStatus,
        SyncStatus.failed,
      );
      expect(
        (await repository.getById(second.id))!.syncStatus,
        SyncStatus.synced,
      );
      expect(remote.attemptsFor(second.id), 1);
      expect(remote.records.keys, contains(second.id));
    },
  );

  test('temporary failure retries after two seconds and recovers', () async {
    remote = FakeVisitRemoteApi(failuresBeforeSuccess: 1);
    final worker = await start();
    final entry = visit(1);
    await worker.saveVisit(entry);
    await worker.requestSync();
    var stored = (await repository.getById(entry.id))!;
    expect(stored.syncStatus, SyncStatus.failed);
    expect(stored.retryCount, 1);
    expect(stored.nextRetryAt, clock.now.add(const Duration(seconds: 2)));
    scheduler.advance(const Duration(seconds: 2));
    await worker.requestSync();
    stored = (await repository.getById(entry.id))!;
    expect(stored.syncStatus, SyncStatus.synced);
    expect(stored.lastError, isNull);
    expect(stored.nextRetryAt, isNull);
    expect(remote.attemptsFor(entry.id), 2);
  });

  test(
    'offline visits remain pending until connectivity restoration',
    () async {
      connectivity.online = false;
      final worker = await start();
      final entry = visit(1);
      await worker.saveVisit(entry);
      expect(
        (await repository.getById(entry.id))!.syncStatus,
        SyncStatus.pending,
      );
      expect(remote.attemptsFor(entry.id), 0);
      connectivity.setOnline(true);
      await Future<void>.delayed(Duration.zero);
      await worker.requestSync();
      expect(
        (await repository.getById(entry.id))!.syncStatus,
        SyncStatus.synced,
      );
    },
  );

  test('concurrent triggers share one worker and one upload', () async {
    final blocking = BlockingRemote();
    final worker = await start(api: blocking);
    final entry = visit(1);
    await repository.save(entry);
    final first = worker.requestSync();
    final second = worker.requestSync();
    final third = worker.onForegroundResume();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(blocking.attempts, 1);
    blocking.gate.complete();
    await Future.wait([first, second, third]);
    expect(blocking.attempts, 1);
    expect((await repository.getById(entry.id))!.syncStatus, SyncStatus.synced);
  });

  test(
    'saving returns after local persistence while upload is still running',
    () async {
      final blocking = BlockingRemote();
      final worker = await start(api: blocking);
      final entry = visit(1);
      await worker.saveVisit(entry);
      expect(await repository.getById(entry.id), isNotNull);
      expect(
        (await repository.getById(entry.id))!.syncStatus,
        isNot(SyncStatus.synced),
      );
      blocking.gate.complete();
      await worker.requestSync();
      expect(
        (await repository.getById(entry.id))!.syncStatus,
        SyncStatus.synced,
      );
    },
  );

  test(
    'startup recovers syncing and processes visits from previous days',
    () async {
      final old = visit(
        1,
        createdAt: clock.now.subtract(const Duration(days: 3)),
      );
      await repository.save(old);
      await repository.updateSyncMetadata(
        old.id,
        syncStatus: SyncStatus.syncing,
        retryCount: 0,
        updatedAt: clock.now,
      );
      await start();
      expect((await repository.getById(old.id))!.syncStatus, SyncStatus.synced);
      expect(remote.attemptsFor(old.id), 1);
    },
  );

  test('backoff grows and caps at sixty seconds', () {
    expect(
      [
        for (var count = 1; count <= 8; count++)
          VisitSyncEngine.retryDelay(count).inSeconds,
      ],
      [2, 4, 8, 16, 32, 60, 60, 60],
    );
  });

  test('manual retry bypasses retry time', () async {
    remote = FakeVisitRemoteApi(failuresBeforeSuccess: 1);
    final worker = await start();
    final entry = visit(1);
    await worker.saveVisit(entry);
    await worker.requestSync();
    await worker.retryNow();
    expect((await repository.getById(entry.id))!.syncStatus, SyncStatus.synced);
  });

  test('disposing cancels a scheduled retry', () async {
    remote = FakeVisitRemoteApi(failuresBeforeSuccess: 1);
    final worker = await start();
    await worker.saveVisit(visit(1));
    await worker.requestSync();
    final scheduled = scheduler.tasks.last;
    expect(scheduled.cancelled, isFalse);
    await worker.dispose();
    engine = null;
    expect(scheduled.cancelled, isTrue);
  });

  test('remote timeout becomes a persisted failure', () async {
    final blocking = BlockingRemote();
    final worker = await start(
      api: blocking,
      timeout: const Duration(milliseconds: 5),
    );
    final entry = visit(1);
    await worker.saveVisit(entry);
    await worker.requestSync();
    final stored = (await repository.getById(entry.id))!;
    expect(stored.syncStatus, SyncStatus.failed);
    expect(stored.retryCount, 1);
    expect(stored.lastError, contains('TimeoutException'));
    blocking.gate.complete();
  });

  test('network loss during a batch leaves the next visit pending', () async {
    final blocking = BlockingRemote();
    final worker = await start(api: blocking);
    final first = visit(1);
    final second = visit(2);
    await repository.save(first);
    await repository.save(second);
    final running = worker.requestSync();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(blocking.attempts, 1);
    connectivity.setOnline(false);
    blocking.gate.complete();
    await running;
    expect((await repository.getById(first.id))!.syncStatus, SyncStatus.synced);
    expect(
      (await repository.getById(second.id))!.syncStatus,
      SyncStatus.pending,
    );
    connectivity.setOnline(true);
    await Future<void>.delayed(Duration.zero);
    await worker.requestSync();
    expect(
      (await repository.getById(second.id))!.syncStatus,
      SyncStatus.synced,
    );
  });

  test(
    'background queue error is reported and a later trigger recovers',
    () async {
      final faulting = FaultingRepository(local);
      repository = faulting;
      final reported = Completer<Object>();
      final worker = VisitSyncEngine(
        repository: repository,
        remote: remote,
        connectivity: connectivity,
        clock: clock.call,
        scheduler: scheduler,
        reportBackgroundError: (error, stackTrace) => reported.complete(error),
      );
      engine = worker;
      await worker.start();
      faulting.failNextQuery = true;
      final entry = visit(1);
      await worker.saveVisit(entry);
      expect(await reported.future, isA<StateError>());
      expect(
        (await repository.getById(entry.id))!.syncStatus,
        SyncStatus.pending,
      );
      await worker.requestSync();
      expect(
        (await repository.getById(entry.id))!.syncStatus,
        SyncStatus.synced,
      );
    },
  );

  test('disposal handles a failed in-flight worker', () async {
    final faulting = FaultingRepository(local);
    repository = faulting;
    final errors = <Object>[];
    final worker = VisitSyncEngine(
      repository: repository,
      remote: remote,
      connectivity: connectivity,
      clock: clock.call,
      scheduler: scheduler,
      reportBackgroundError: (error, stackTrace) => errors.add(error),
    );
    engine = worker;
    await worker.start();
    faulting.failNextQuery = true;
    faulting.queryGate = Completer<void>();
    await worker.saveVisit(visit(1));
    final failed = expectLater(worker.requestSync(), throwsStateError);
    final disposal = worker.dispose();
    faulting.queryGate!.complete();
    await failed;
    await disposal;
    expect(errors, isNotEmpty);
  });
}
