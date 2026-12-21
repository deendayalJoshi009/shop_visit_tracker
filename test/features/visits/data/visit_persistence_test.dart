import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:shop_visit_tracker/core/database/app_database.dart';
import 'package:shop_visit_tracker/features/visits/data/local/visits_local_data_source.dart';
import 'package:shop_visit_tracker/features/visits/data/sqflite_visit_repository.dart';
import 'package:shop_visit_tracker/features/visits/domain/sync_status.dart';
import 'package:shop_visit_tracker/features/visits/domain/visit.dart';
import 'package:shop_visit_tracker/features/visits/domain/visit_outcome.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Directory directory;
  late String dbPath;
  late AppDatabase database;
  late VisitsLocalDataSource local;
  late SqfliteVisitRepository repository;

  Future<void> open() async {
    database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      databasePath: dbPath,
    );
    local = VisitsLocalDataSource(database.database);
    repository = SqfliteVisitRepository(local);
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('shop_visit_test_');
    dbPath = path.join(directory.path, 'visits.db');
    await open();
  });

  tearDown(() async {
    await local.close();
    await database.close();
    await directory.delete(recursive: true);
  });

  Visit visit(
    int number,
    DateTime createdAt, {
    SyncStatus status = SyncStatus.pending,
    DateTime? nextRetryAt,
  }) => Visit(
    id: '00000000-0000-4000-8000-${number.toString().padLeft(12, '0')}',
    shopName: '  Corner Shop $number  ',
    outcome: VisitOutcome.orderPlaced,
    note: '  Follow up  ',
    createdAt: createdAt,
    updatedAt: createdAt,
    syncStatus: status,
    nextRetryAt: nextRetryAt,
  );

  test(
    'new visit has UUID, pending status, zero retries and nullable copy clears',
    () {
      final created = Visit.newVisit(
        shopName: 'Shop',
        outcome: VisitOutcome.shopClosed,
        now: DateTime.utc(2026, 12, 20),
      );
      expect(
        created.id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(created.syncStatus, SyncStatus.pending);
      expect(created.retryCount, 0);
      final changed = created.copyWith(note: 'Note').copyWith(note: null);
      expect(changed.note, isNull);
      expect(created.note, isNull);
    },
  );

  test('save trims data, rejects blanks and duplicate IDs', () async {
    final original = visit(1, DateTime.utc(2026, 12, 20));
    await repository.save(original);
    final stored = (await repository.getById(original.id))!;
    expect(stored.shopName, 'Corner Shop 1');
    expect(stored.note, 'Follow up');
    expect(stored.createdAt, original.createdAt);
    expect(stored.outcome, original.outcome);
    await expectLater(repository.save(original), throwsA(isA<Exception>()));
    expect((await repository.getById(original.id))!.shopName, 'Corner Shop 1');
    expect(
      () => repository.save(original.copyWith(shopName: '  ')),
      throwsArgumentError,
    );
  });

  test('concurrent inserts with one ID cannot overwrite each other', () async {
    final original = visit(1, DateTime(2026, 12, 20));
    final conflicting = original.copyWith(shopName: 'Other Shop');
    Future<bool> attempt(Visit value) async {
      try {
        await repository.save(value);
        return true;
      } catch (_) {
        return false;
      }
    }

    final results = await Future.wait([
      attempt(original),
      attempt(conflicting),
    ]);
    expect(results.where((success) => success), hasLength(1));
    final stored = await repository.getById(original.id);
    expect(stored!.shopName, anyOf('Corner Shop 1', 'Other Shop'));
    expect(
      await repository.getTodayVisits(DateTime(2026, 12, 20, 12)),
      hasLength(1),
    );
  });

  test('visits survive closing and reopening the file database', () async {
    final original = visit(2, DateTime.utc(2026, 12, 20, 12));
    await repository.save(original);
    await local.close();
    await database.close();
    await open();
    final restored = (await repository.getById(original.id))!;
    expect(restored.shopName, 'Corner Shop 2');
    expect(restored.createdAt, original.createdAt);
    expect(restored.syncStatus, SyncStatus.pending);
  });

  test(
    'today includes local midnight, excludes next midnight, newest first',
    () async {
      final today = DateTime(2026, 12, 20, 12);
      await repository.save(visit(1, DateTime(2026, 12, 19, 23, 59, 59)));
      await repository.save(visit(2, DateTime(2026, 12, 20)));
      await repository.save(visit(3, DateTime(2026, 12, 20, 15)));
      await repository.save(visit(4, DateTime(2026, 12, 21)));
      final rows = await repository.getTodayVisits(today);
      expect(rows.map((row) => row.id), [
        visit(3, today).id,
        visit(2, today).id,
      ]);
      final nextDay = await repository.getTodayVisits(
        DateTime(2026, 12, 21, 12),
      );
      expect(nextDay.map((row) => row.id), [visit(4, today).id]);
    },
  );

  test(
    'queue includes pending and only failed visits due across dates',
    () async {
      final now = DateTime.utc(2026, 12, 20, 12);
      await repository.save(visit(1, now.subtract(const Duration(days: 3))));
      for (final (number, status, retryAt) in [
        (2, SyncStatus.failed, now),
        (3, SyncStatus.failed, now.add(const Duration(seconds: 1))),
        (4, SyncStatus.synced, null),
        (5, SyncStatus.syncing, null),
      ]) {
        await local.insert(
          visit(number, now, status: status, nextRetryAt: retryAt),
        );
      }
      final due = await repository.dueForSync(now);
      expect(due.map((row) => row.id), [visit(1, now).id, visit(2, now).id]);
      expect(
        await repository.dueForSync(now, includeFailedEarly: true),
        hasLength(3),
      );
    },
  );

  test(
    'targeted metadata update preserves visit contents and clears nullable values',
    () async {
      final createdAt = DateTime.utc(2026, 12, 20, 10);
      final original = visit(1, createdAt);
      await repository.save(original);
      await repository.updateSyncMetadata(
        original.id,
        syncStatus: SyncStatus.failed,
        retryCount: 1,
        updatedAt: createdAt.add(const Duration(minutes: 1)),
        lastSyncAttemptAt: createdAt.add(const Duration(minutes: 1)),
        nextRetryAt: createdAt.add(const Duration(minutes: 5)),
        lastError: 'Offline',
      );
      var stored = (await repository.getById(original.id))!;
      expect(stored.shopName, 'Corner Shop 1');
      expect(stored.note, 'Follow up');
      expect(stored.outcome, original.outcome);
      expect(stored.createdAt, createdAt);
      expect(stored.retryCount, 1);
      expect(stored.lastError, 'Offline');
      await repository.updateSyncMetadata(
        original.id,
        syncStatus: SyncStatus.synced,
        retryCount: 1,
        updatedAt: createdAt.add(const Duration(minutes: 2)),
        syncedAt: createdAt.add(const Duration(minutes: 2)),
      );
      stored = (await repository.getById(original.id))!;
      expect(stored.nextRetryAt, isNull);
      expect(stored.lastError, isNull);
      expect(stored.syncedAt, isNotNull);
      expect(stored.shopName, 'Corner Shop 1');
    },
  );

  test(
    'interrupted syncing is recovered without changing visit contents',
    () async {
      final now = DateTime.utc(2026, 12, 20);
      final original = visit(1, now);
      await repository.save(original);
      await repository.updateSyncMetadata(
        original.id,
        syncStatus: SyncStatus.syncing,
        retryCount: 2,
        updatedAt: now.add(const Duration(minutes: 1)),
        lastSyncAttemptAt: now,
      );
      await repository.resetSyncing();
      final restored = (await repository.getById(original.id))!;
      expect(restored.syncStatus, SyncStatus.pending);
      expect(restored.retryCount, 2);
      expect(restored.shopName, 'Corner Shop 1');
      expect((await repository.dueForSync(now)).single.id, original.id);
    },
  );
}
