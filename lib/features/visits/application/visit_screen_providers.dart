import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/visit.dart';
import 'sync_providers.dart';
import 'visit_providers.dart';

final todayVisitsProvider = StreamProvider.autoDispose
    .family<List<Visit>, DateTime>((ref, day) async* {
      final repository = await ref.watch(visitRepositoryProvider.future);
      yield* repository.watchTodayVisits(day);
    });

final connectivityAvailabilityProvider = StreamProvider.autoDispose<bool>((
  ref,
) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield await service.isAvailable;
  yield* service.changes;
});
