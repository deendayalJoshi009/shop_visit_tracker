import 'package:uuid/uuid.dart';

import 'sync_status.dart';
import 'visit_outcome.dart';

const _unset = Object();

/// An immutable shop visit and its local synchronization state.
class Visit {
  const Visit({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.createdAt,
    required this.updatedAt,
    required this.syncStatus,
    this.note,
    this.retryCount = 0,
    this.lastSyncAttemptAt,
    this.nextRetryAt,
    this.syncedAt,
    this.lastError,
  });

  factory Visit.newVisit({
    required String shopName,
    required VisitOutcome outcome,
    String? note,
    DateTime? now,
    Uuid? uuid,
  }) {
    final timestamp = now ?? DateTime.now();
    return Visit(
      id: (uuid ?? const Uuid()).v4(),
      shopName: shopName,
      outcome: outcome,
      note: note,
      createdAt: timestamp,
      updatedAt: timestamp,
      syncStatus: SyncStatus.pending,
    );
  }

  final String id;
  final String shopName;
  final VisitOutcome outcome;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;
  final int retryCount;
  final DateTime? lastSyncAttemptAt;
  final DateTime? nextRetryAt;
  final DateTime? syncedAt;
  final String? lastError;

  Visit copyWith({
    String? shopName,
    VisitOutcome? outcome,
    Object? note = _unset,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
    int? retryCount,
    Object? lastSyncAttemptAt = _unset,
    Object? nextRetryAt = _unset,
    Object? syncedAt = _unset,
    Object? lastError = _unset,
  }) => Visit(
    id: id,
    shopName: shopName ?? this.shopName,
    outcome: outcome ?? this.outcome,
    note: identical(note, _unset) ? this.note : note as String?,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    syncStatus: syncStatus ?? this.syncStatus,
    retryCount: retryCount ?? this.retryCount,
    lastSyncAttemptAt: identical(lastSyncAttemptAt, _unset)
        ? this.lastSyncAttemptAt
        : lastSyncAttemptAt as DateTime?,
    nextRetryAt: identical(nextRetryAt, _unset)
        ? this.nextRetryAt
        : nextRetryAt as DateTime?,
    syncedAt: identical(syncedAt, _unset)
        ? this.syncedAt
        : syncedAt as DateTime?,
    lastError: identical(lastError, _unset)
        ? this.lastError
        : lastError as String?,
  );
}
