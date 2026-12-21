import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/sync_status.dart';
import '../../domain/visit.dart';

class VisitCard extends StatelessWidget {
  const VisitCard({required this.visit, required this.onRetry, super.key});

  final Visit visit;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final status = visit.syncStatus;
    final (label, icon, color) = switch (status) {
      SyncStatus.pending => ('Pending', Icons.schedule, AppTheme.warning),
      SyncStatus.syncing => ('Syncing', Icons.sync, AppTheme.primary),
      SyncStatus.synced => ('Synced', Icons.check_circle, AppTheme.success),
      SyncStatus.failed => ('Failed', Icons.error_outline, AppTheme.error),
    };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  visit.shopName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Semantics(
                  label: 'Sync status: $label',
                  child: Chip(
                    avatar: Icon(icon, color: color, size: 18),
                    label: Text(label, style: TextStyle(color: color)),
                    backgroundColor: color.withValues(alpha: 0.08),
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              visit.outcome.label,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (visit.note case final note? when note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(note, maxLines: 3, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.access_time,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      DateFormat.jm().format(visit.createdAt.toLocal()),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                if (status == SyncStatus.failed)
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry sync'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
