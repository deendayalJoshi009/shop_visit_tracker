import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../data/local/visits_local_data_source.dart';
import '../data/sqflite_visit_repository.dart';
import '../domain/repositories/visit_repository.dart';

final appDatabaseProvider = FutureProvider.autoDispose<AppDatabase>((
  ref,
) async {
  final database = await AppDatabase.open();
  if (!ref.mounted) {
    await database.close();
    throw StateError('Database provider disposed during open');
  }
  ref.onDispose(() => unawaited(database.close()));
  return database;
});

final visitsLocalDataSourceProvider =
    FutureProvider.autoDispose<VisitsLocalDataSource>((ref) async {
      final appDatabase = await ref.watch(appDatabaseProvider.future);
      final local = VisitsLocalDataSource(appDatabase.database);
      ref.onDispose(() => unawaited(local.close()));
      return local;
    });

final visitRepositoryProvider = FutureProvider.autoDispose<VisitRepository>((
  ref,
) async {
  final local = await ref.watch(visitsLocalDataSourceProvider.future);
  return SqfliteVisitRepository(local);
});
