import 'dart:async';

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
) {
  final service = ref.watch(connectivityServiceProvider);
  late final StreamController<bool> controller;
  StreamSubscription<bool>? subscription;
  var eventObserved = false;
  bool? lastValue;

  void emit(bool available) {
    if (controller.isClosed || available == lastValue) return;
    lastValue = available;
    controller.add(available);
  }

  controller = StreamController<bool>(
    onListen: () {
      subscription = service.changes.listen((available) {
        eventObserved = true;
        emit(available);
      }, onError: controller.addError);
      unawaited(
        service.isAvailable.then<void>((available) {
          if (!eventObserved) emit(available);
        }, onError: controller.addError),
      );
    },
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
});
