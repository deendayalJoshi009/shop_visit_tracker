import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sync_providers.dart';

/// Starts synchronization in the real app without involving the bootstrap test.
class SyncBootstrap extends ConsumerStatefulWidget {
  const SyncBootstrap({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SyncBootstrap> createState() => _SyncBootstrapState();
}

class _SyncBootstrapState extends ConsumerState<SyncBootstrap>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        ref
            .read(visitSyncEngineProvider.future)
            .then((engine) => engine.onForegroundResume())
            .catchError((Object error, StackTrace stackTrace) {
              developer.log(
                'Foreground visit sync failed',
                error: error,
                stackTrace: stackTrace,
              );
            }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(visitSyncEngineProvider);
    return widget.child;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
