import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../data/remote/visit_remote_api.dart';
import 'visit_providers.dart';
import 'visit_sync_engine.dart';

final visitRemoteApiProvider = Provider<VisitRemoteApi>(
  (ref) => FakeVisitRemoteApi(),
);

final connectivityServiceProvider = Provider.autoDispose<ConnectivityService>((
  ref,
) {
  final service = DeviceConnectivityService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

final visitSyncEngineProvider = FutureProvider.autoDispose<VisitSyncEngine>((
  ref,
) async {
  final repository = await ref.watch(visitRepositoryProvider.future);
  final remote = ref.watch(visitRemoteApiProvider);
  final connectivity = ref.watch(connectivityServiceProvider);
  final engine = VisitSyncEngine(
    repository: repository,
    remote: remote,
    connectivity: connectivity,
  );
  ref.onDispose(() => unawaited(engine.dispose()));
  await engine.start();
  return engine;
});
