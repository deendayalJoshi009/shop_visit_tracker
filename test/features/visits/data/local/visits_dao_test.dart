import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_visit_tracker/features/visits/data/local/app_database.dart';
import 'package:shop_visit_tracker/features/visits/data/local/visits_dao.dart';

void main() {
  late AppDatabase database;
  late VisitsDao dao;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    dao = VisitsDao(database);
  });

  tearDown(() async => database.close());

  Future<void> addVisit(String id, DateTime createdAt, String status,
      {DateTime? nextRetryAt}) async {
    await database.into(database.visits).insert(VisitsCompanion.insert(
      id: id,
      shopName: 'Corner Shop',
      outcome: 'orderPlaced',
      createdAt: createdAt,
      syncStatus: status,
      nextRetryAt: Value(nextRetryAt),
    ));
  }

  test('today includes local midnight and excludes the next midnight', () async {
    final today = DateTime(2026, 12, 20, 12);
    await addVisit('yesterday', DateTime(2026, 12, 19, 23, 59, 59), 'pending');
    await addVisit('midnight', DateTime(2026, 12, 20), 'pending');
    await addVisit('later', DateTime(2026, 12, 20, 15), 'synced');
    await addVisit('tomorrow', DateTime(2026, 12, 21), 'pending');

    final rows = await dao.watchToday(today).first;
    expect(rows.map((row) => row.id), ['later', 'midnight']);
  });

  test('due query includes pending and failed visits whose retry is due', () async {
    final now = DateTime(2026, 12, 20, 12);
    await addVisit('pending', now, 'pending');
    await addVisit('due', now, 'failed', nextRetryAt: now);
    await addVisit('early', now, 'failed', nextRetryAt: now.add(const Duration(seconds: 1)));
    await addVisit('synced', now, 'synced');
    await addVisit('syncing', now, 'syncing');

    final rows = await dao.dueForSync(now);
    expect(rows.map((row) => row.id), containsAll(['pending', 'due']));
    expect(rows, hasLength(2));
  });
}
