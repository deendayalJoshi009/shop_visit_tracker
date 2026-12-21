import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../application/sync_providers.dart';
import '../../application/visit_screen_providers.dart';
import '../../data/remote/visit_remote_api.dart';
import '../../domain/sync_status.dart';
import '../../domain/visit.dart';
import '../widgets/visit_card.dart';
import 'log_visit_screen.dart';

class TodayVisitsScreen extends ConsumerStatefulWidget {
  const TodayVisitsScreen({super.key});

  @override
  ConsumerState<TodayVisitsScreen> createState() => _TodayVisitsScreenState();
}

class _TodayVisitsScreenState extends ConsumerState<TodayVisitsScreen>
    with WidgetsBindingObserver {
  late DateTime _day = _localDay(DateTime.now());
  Timer? _dayTimer;
  bool _syncingManually = false;

  static DateTime _localDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleDayChange();
  }

  void _scheduleDayChange() {
    _dayTimer?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _dayTimer = Timer(tomorrow.difference(now), () {
      _refreshDay();
      _scheduleDayChange();
    });
  }

  void _refreshDay() {
    final day = _localDay(DateTime.now());
    if (day != _day && mounted) setState(() => _day = day);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDay();
      _scheduleDayChange();
    }
  }

  @override
  void dispose() {
    _dayTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _manualSync() async {
    if (_syncingManually) return;
    setState(() => _syncingManually = true);
    try {
      final engine = await ref.read(visitSyncEngineProvider.future);
      await engine.retryNow();
    } catch (_) {
      if (mounted) _showMessage('Sync could not start. Please try again.');
    } finally {
      if (mounted) setState(() => _syncingManually = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openLogVisit() async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const LogVisitScreen()));
    if (saved == true && mounted) {
      _showMessage('Visit saved on this device');
    }
  }

  @override
  Widget build(BuildContext context) {
    final visits = ref.watch(todayVisitsProvider(_day));
    final connectivity = ref.watch(connectivityAvailabilityProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop Visit Tracker'),
        actions: [
          IconButton(
            tooltip: 'Sync now',
            onPressed: _syncingManually ? null : _manualSync,
            icon: _syncingManually
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
          if (kDebugMode)
            PopupMenuButton<String>(
              tooltip: 'Debug options',
              onSelected: (value) {
                if (value == 'failNext') {
                  final remote = ref.read(visitRemoteApiProvider);
                  if (remote is FakeVisitRemoteApi) {
                    remote.failNextRequests(1);
                    _showMessage('Next remote sync will fail once');
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'failNext',
                  child: Text('Fail next sync (debug)'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: visits.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => _errorState(),
              data: (rows) => _visitList(rows, connectivity),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _openLogVisit,
                icon: const Icon(Icons.add),
                label: const Text('Log New Visit'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorState() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 40, color: AppTheme.error),
          const SizedBox(height: 12),
          const Text('Could not load visits'),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => ref.invalidate(todayVisitsProvider(_day)),
            child: const Text('Try again'),
          ),
        ],
      ),
    ),
  );

  Widget _visitList(List<Visit> rows, AsyncValue<bool> connectivity) {
    final synced = rows
        .where((visit) => visit.syncStatus == SyncStatus.synced)
        .length;
    final status = connectivity.when(
      data: (online) => online ? 'Online' : 'Offline',
      error: (error, stack) => 'Network unknown',
      loading: () => 'Checking network',
    );
    final online = connectivity.asData?.value;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(
          DateFormat('EEEE, d MMMM yyyy').format(_day),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              online == true ? Icons.wifi : Icons.wifi_off,
              size: 18,
              color: online == true ? AppTheme.success : AppTheme.warning,
            ),
            const SizedBox(width: 8),
            Text(status, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            _summaryCard('Total', rows.length, AppTheme.primary),
            const SizedBox(width: 8),
            _summaryCard('Synced', synced, AppTheme.success),
            const SizedBox(width: 8),
            _summaryCard('Unsynced', rows.length - synced, AppTheme.warning),
          ],
        ),
        const SizedBox(height: 24),
        Text('Today’s visits', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (rows.isEmpty) _emptyState(),
        for (final visit in rows) ...[
          VisitCard(visit: visit, onRetry: _manualSync),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _summaryCard(String label, int count, Color color) => Expanded(
    child: Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$count',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(color: color),
            ),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ),
  );

  Widget _emptyState() => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Column(
        children: [
          Icon(
            Icons.storefront_outlined,
            size: 48,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            'No visits logged today',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Your visits will appear here after you log them.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}
