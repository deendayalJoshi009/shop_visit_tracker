import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// Owns the SQLite connection. The filename differs from the legacy Drift DB.
class AppDatabase {
  AppDatabase._(this.database);

  static const filename = 'shop_visit_tracker_v1.db';
  static const schemaVersion = 1;

  final Database database;

  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? databasePath,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final location =
        databasePath ??
        path.join(await selectedFactory.getDatabasesPath(), filename);
    final db = await selectedFactory.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE visits (
              id TEXT PRIMARY KEY NOT NULL,
              shop_name TEXT NOT NULL,
              outcome TEXT NOT NULL,
              note TEXT,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              sync_status TEXT NOT NULL,
              retry_count INTEGER NOT NULL DEFAULT 0,
              last_sync_attempt_at INTEGER,
              next_retry_at INTEGER,
              synced_at INTEGER,
              last_error TEXT
            )
          ''');
          await db.execute(
            'CREATE INDEX visits_created_at_idx ON visits(created_at DESC)',
          );
          await db.execute('''
            CREATE INDEX visits_sync_queue_idx
            ON visits(sync_status, next_retry_at, created_at)
          ''');
        },
        onUpgrade: (_, oldVersion, newVersion) => throw StateError(
          'Unsupported database upgrade: $oldVersion to $newVersion',
        ),
      ),
    );
    return AppDatabase._(db);
  }

  Future<void> close() => database.close();
}
