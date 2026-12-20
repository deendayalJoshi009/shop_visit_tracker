import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'visits_table.dart';

part 'app_database.g.dart';

/// SQLite database. An injected executor allows fast in-memory tests.
@DriftDatabase(tables: [Visits])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'shop_visits'));

  @override
  int get schemaVersion => 1;
}
