import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_visit_tracker/app.dart';
import 'package:shop_visit_tracker/core/network/connectivity_service.dart';
import 'package:shop_visit_tracker/features/visits/application/sync_providers.dart';
import 'package:shop_visit_tracker/features/visits/application/visit_providers.dart';
import 'package:shop_visit_tracker/features/visits/application/visit_sync_engine.dart';
import 'package:shop_visit_tracker/features/visits/data/remote/visit_remote_api.dart';
import 'package:shop_visit_tracker/features/visits/domain/repositories/visit_repository.dart';
import 'package:shop_visit_tracker/features/visits/domain/sync_status.dart';
import 'package:shop_visit_tracker/features/visits/domain/visit.dart';
import 'package:shop_visit_tracker/features/visits/domain/visit_outcome.dart';
import 'package:shop_visit_tracker/features/visits/presentation/widgets/visit_card.dart';

class TestRepository implements VisitRepository {
  final visits = <Visit>[];
  final changes = StreamController<void>.broadcast();
  Completer<void>? saveGate;
  bool failSave = false;
  int saveCalls = 0;

  void notify() => changes.add(null);

  @override
  Stream<List<Visit>> watchTodayVisits(DateTime now) async* {
    yield await getTodayVisits(now);
    yield* changes.stream.asyncMap((_) => getTodayVisits(now));
  }

  @override
  Future<void> save(Visit visit) async {
    saveCalls++;
    if (saveGate case final gate?) await gate.future;
    if (failSave) throw StateError('Local save failed');
    visits.add(visit);
    notify();
  }

  @override
  Future<Visit?> getById(String id) async {
    for (final visit in visits) {
      if (visit.id == id) return visit;
    }
    return null;
  }

  @override
  Future<List<Visit>> getTodayVisits(DateTime now) async {
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    return visits
        .where(
          (visit) =>
              !visit.createdAt.isBefore(start) && visit.createdAt.isBefore(end),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<List<Visit>> dueForSync(
    DateTime now, {
    bool includeFailedEarly = false,
  }) async => visits
      .where(
        (visit) =>
            visit.syncStatus == SyncStatus.pending ||
            (visit.syncStatus == SyncStatus.failed &&
                (includeFailedEarly ||
                    visit.nextRetryAt == null ||
                    !visit.nextRetryAt!.isAfter(now))),
      )
      .toList();

  @override
  Future<void> update(Visit visit) async {
    final index = visits.indexWhere((value) => value.id == visit.id);
    visits[index] = visit;
    notify();
  }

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
  }) async {
    final index = visits.indexWhere((visit) => visit.id == id);
    visits[index] = visits[index].copyWith(
      syncStatus: syncStatus,
      retryCount: retryCount,
      updatedAt: updatedAt,
      lastSyncAttemptAt: lastSyncAttemptAt,
      nextRetryAt: nextRetryAt,
      syncedAt: syncedAt,
      lastError: lastError,
    );
    notify();
  }

  @override
  Future<void> resetSyncing() async {
    for (var i = 0; i < visits.length; i++) {
      if (visits[i].syncStatus == SyncStatus.syncing) {
        visits[i] = visits[i].copyWith(syncStatus: SyncStatus.pending);
      }
    }
    notify();
  }
}

class TestConnectivity implements ConnectivityService {
  final controller = StreamController<bool>.broadcast();
  bool online = false;
  Completer<bool>? initialCheck;

  void setOnline(bool value) {
    online = value;
    controller.add(value);
  }

  @override
  Future<bool> get isAvailable => initialCheck?.future ?? Future.value(online);

  @override
  Stream<bool> get changes => controller.stream;

  @override
  Future<void> dispose() => controller.close();
}

void main() {
  late TestRepository repository;
  late TestConnectivity connectivity;
  late VisitSyncEngine engine;

  setUp(() async {
    repository = TestRepository();
    connectivity = TestConnectivity();
    engine = VisitSyncEngine(
      repository: repository,
      remote: FakeVisitRemoteApi(),
      connectivity: connectivity,
    );
    await engine.start();
  });

  tearDown(() async {
    await engine.dispose();
    await repository.changes.close();
    await connectivity.dispose();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          visitRepositoryProvider.overrideWith((ref) async => repository),
          connectivityServiceProvider.overrideWith((ref) => connectivity),
          visitSyncEngineProvider.overrideWith((ref) async => engine),
        ],
        child: const ShopVisitTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fillForm(WidgetTester tester) async {
    await tester.tap(find.text('Log New Visit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Corner Shop');
    await tester.tap(find.byType(DropdownButtonFormField<VisitOutcome>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order Placed').last);
    await tester.pumpAndSettle();
  }

  testWidgets('application launches with title and empty visits state', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('Shop Visit Tracker'), findsOneWidget);
    expect(find.text('No visits logged today'), findsOneWidget);
    expect(find.text('Log New Visit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shop name and outcome are required', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Log New Visit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Visit'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a shop name'), findsOneWidget);
    expect(find.text('Choose an outcome'), findsOneWidget);
    expect(repository.visits, isEmpty);
  });

  testWidgets('successful local save returns home and updates the list', (
    tester,
  ) async {
    await pumpApp(tester);
    await fillForm(tester);
    await tester.tap(find.text('Save Visit'));
    await tester.pumpAndSettle();
    expect(find.text('Corner Shop'), findsOneWidget);
    expect(find.text('Visit saved on this device'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(repository.visits, hasLength(1));
  });

  testWidgets('sync status changes update the visible visit card', (
    tester,
  ) async {
    final entry = Visit.newVisit(
      shopName: 'Status Shop',
      outcome: VisitOutcome.followUpNeeded,
    );
    repository.visits.add(entry);
    await pumpApp(tester);
    expect(find.text('Pending'), findsOneWidget);
    await repository.updateSyncMetadata(
      entry.id,
      syncStatus: SyncStatus.synced,
      retryCount: 0,
      updatedAt: DateTime.now(),
      syncedAt: DateTime.now(),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(VisitCard),
        matching: find.text('Synced'),
      ),
      findsOneWidget,
    );
    expect(find.text('Pending'), findsNothing);
  });

  testWidgets('rapid taps create one visit', (tester) async {
    repository.saveGate = Completer<void>();
    await pumpApp(tester);
    await fillForm(tester);
    await tester.tap(find.text('Save Visit'));
    await tester.tap(find.text('Save Visit'));
    await tester.pump();
    expect(repository.saveCalls, 1);
    repository.saveGate!.complete();
    await tester.pumpAndSettle();
    expect(repository.visits, hasLength(1));
  });

  testWidgets('failed local save keeps form contents', (tester) async {
    repository.failSave = true;
    await pumpApp(tester);
    await fillForm(tester);
    await tester.tap(find.text('Save Visit'));
    await tester.pumpAndSettle();
    expect(
      find.text('Visit could not be saved on this device. Try again.'),
      findsOneWidget,
    );
    expect(find.text('Corner Shop'), findsOneWidget);
    expect(find.text('Log Visit'), findsOneWidget);
    expect(repository.visits, isEmpty);
  });

  testWidgets('long visit details fit on a small screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final entry = Visit.newVisit(
      shopName: 'A very long neighborhood shop name that should not overflow',
      outcome: VisitOutcome.followUpNeeded,
      note:
          'A long note about the visit that should remain readable even on a small screen. ' *
          3,
    ).copyWith(syncStatus: SyncStatus.failed);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: SingleChildScrollView(
              child: VisitCard(visit: entry, onRetry: () {}),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('network event during initial check keeps the latest indicator', (
    tester,
  ) async {
    connectivity.initialCheck = Completer<bool>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          visitRepositoryProvider.overrideWith((ref) async => repository),
          connectivityServiceProvider.overrideWith((ref) => connectivity),
          visitSyncEngineProvider.overrideWith((ref) async => engine),
        ],
        child: const ShopVisitTrackerApp(),
      ),
    );
    await tester.pump();
    connectivity.setOnline(true);
    connectivity.initialCheck!.complete(false);
    connectivity.initialCheck = null;
    await tester.pumpAndSettle();
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Offline'), findsNothing);
  });
}
