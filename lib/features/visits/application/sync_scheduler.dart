import 'dart:async';

abstract class ScheduledSync {
  void cancel();
}

abstract class SyncScheduler {
  ScheduledSync schedule(Duration delay, void Function() callback);
}

class TimerSyncScheduler implements SyncScheduler {
  const TimerSyncScheduler();

  @override
  ScheduledSync schedule(Duration delay, void Function() callback) =>
      _TimerHandle(Timer(delay, callback));
}

class _TimerHandle implements ScheduledSync {
  _TimerHandle(this.timer);

  final Timer timer;

  @override
  void cancel() => timer.cancel();
}
