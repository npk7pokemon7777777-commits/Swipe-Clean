import 'package:flutter_test/flutter_test.dart';
import 'package:swipeclean/domain/logic/recycle_bin_logic.dart';
import 'package:swipeclean/domain/models/scanned_file.dart';

void main() {
  test('partitions expired entries at 30-day retention and computes days remaining', () {
    final now = DateTime(2026, 4, 1, 12, 0).millisecondsSinceEpoch;
    final day15Ago = now - const Duration(days: 15).inMilliseconds;
    final day31Ago = now - const Duration(days: 31).inMilliseconds;

    final entries = [
      RecycleBinEntry(
        id: 'fresh',
        originalPath: '/a',
        binPath: '/bin/a',
        contentUri: null,
        name: 'a.pdf',
        sizeBytes: 1000,
        mimeType: 'application/pdf',
        category: MediaCategory.documents,
        isMediaStore: false,
        deletedAtMs: day15Ago,
        retentionDays: 30,
      ),
      RecycleBinEntry(
        id: 'old',
        originalPath: '/b',
        binPath: '/bin/b',
        contentUri: null,
        name: 'b.pdf',
        sizeBytes: 2000,
        mimeType: 'application/pdf',
        category: MediaCategory.documents,
        isMediaStore: false,
        deletedAtMs: day31Ago,
        retentionDays: 30,
      ),
    ];

    expect(RecycleBinLogic.daysRemaining(entries[0], nowMs: now), 15);
    expect(RecycleBinLogic.daysRemaining(entries[1], nowMs: now), 0);

    final partition = RecycleBinLogic.partitionExpired(entries, nowMs: now);
    expect(partition.active.map((e) => e.id).toList(), ['fresh']);
    expect(partition.expired.map((e) => e.id).toList(), ['old']);
  });
}
