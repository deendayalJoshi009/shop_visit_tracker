import 'package:equatable/equatable.dart';

import 'sync_status.dart';
import 'visit_outcome.dart';

/// A locally persisted shop visit, including its upload metadata.
class Visit extends Equatable {
  const Visit({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.createdAt,
    required this.syncStatus,
    this.note,
    this.attemptCount = 0,
    this.lastAttemptAt,
    this.nextRetryAt,
    this.lastError,
    this.syncedAt,
  });

  final String id;
  final String shopName;
  final VisitOutcome outcome;
  final String? note;
  final DateTime createdAt;
  final SyncStatus syncStatus;
  final int attemptCount;
  final DateTime? lastAttemptAt;
  final DateTime? nextRetryAt;
  final String? lastError;
  final DateTime? syncedAt;

  @override
  List<Object?> get props => [
    id, shopName, outcome, note, createdAt, syncStatus, attemptCount,
    lastAttemptAt, nextRetryAt, lastError, syncedAt,
  ];
}
