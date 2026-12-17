import '../models/scanned_file.dart';

class RecycleBinPartition {
  const RecycleBinPartition({
    required this.active,
    required this.expired,
  });

  final List<RecycleBinEntry> active;
  final List<RecycleBinEntry> expired;
}

class RecycleBinLogic {
  static int daysRemaining(
    RecycleBinEntry entry, {
    required int nowMs,
    int? overrideRetentionDays,
  }) {
    final retention = overrideRetentionDays ?? entry.retentionDays;
    final expiryMs = entry.deletedAtMs + Duration(days: retention).inMilliseconds;
    final diffMs = expiryMs - nowMs;
    if (diffMs <= 0) return 0;
    return (diffMs / Duration.millisecondsPerDay).ceil();
  }

  static bool isExpired(
    RecycleBinEntry entry, {
    required int nowMs,
    int? overrideRetentionDays,
  }) {
    final retention = overrideRetentionDays ?? entry.retentionDays;
    final expiryMs = entry.deletedAtMs + Duration(days: retention).inMilliseconds;
    return nowMs >= expiryMs;
  }

  static RecycleBinPartition partitionExpired(
    List<RecycleBinEntry> entries, {
    required int nowMs,
    int? overrideRetentionDays,
  }) {
    final active = <RecycleBinEntry>[];
    final expired = <RecycleBinEntry>[];

    for (final entry in entries) {
      if (isExpired(entry, nowMs: nowMs, overrideRetentionDays: overrideRetentionDays)) {
        expired.add(entry);
      } else {
        active.add(entry);
      }
    }

    return RecycleBinPartition(active: active, expired: expired);
  }
}
