import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

abstract class ConnectivityService {
  Future<bool> get isAvailable;
  Stream<bool> get changes;
  Future<void> dispose();
}

/// Connectivity is only a hint; uploads can still fail while this reports true.
class DeviceConnectivityService implements ConnectivityService {
  DeviceConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity() {
    _subscription = _connectivity.onConnectivityChanged.listen(
      (results) => _changes.add(_available(results)),
      onError: (Object error, StackTrace stackTrace) =>
          _changes.addError(error, stackTrace),
    );
  }

  final Connectivity _connectivity;
  final _changes = StreamController<bool>.broadcast();
  late final StreamSubscription<List<ConnectivityResult>> _subscription;

  static bool _available(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  @override
  Future<bool> get isAvailable async =>
      _available(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get changes => _changes.stream.distinct();

  @override
  Future<void> dispose() async {
    await _subscription.cancel();
    await _changes.close();
  }
}
