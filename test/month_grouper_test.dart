import 'package:flutter_test/flutter_test.dart';
import 'package:swipeclean/domain/logic/month_grouper.dart';
import 'package:swipeclean/domain/models/scanned_file.dart';

void main() {
  test('groups files by month newest first with accurate counts and total sizes', () {
    final jan = DateTime(2026, 1, 15).millisecondsSinceEpoch;
    final mar1 = DateTime(2026, 3, 2).millisecondsSinceEpoch;
    final mar2 = DateTime(2026, 3, 28).millisecondsSinceEpoch;
    final decPrev = DateTime(2025, 12, 19).millisecondsSinceEpoch;

    final files = [
      ScannedFile(
        id: '1',
        contentUri: null,
        path: '/storage/emulated/0/DCIM/Camera/a.jpg',
        name: 'a.jpg',
        sizeBytes: 1500,
        dateModifiedMs: jan,
        mimeType: 'image/jpeg',
        category: MediaCategory.photos,
        appSource: AppSource.camera,
      ),
      ScannedFile(
        id: '2',
        contentUri: null,
        path: '/storage/emulated/0/DCIM/Camera/b.jpg',
        name: 'b.jpg',
        sizeBytes: 2500,
        dateModifiedMs: mar1,
        mimeType: 'image/jpeg',
        category: MediaCategory.photos,
        appSource: AppSource.camera,
      ),
      ScannedFile(
        id: '3',
        contentUri: null,
        path: '/storage/emulated/0/DCIM/Camera/c.mp4',
        name: 'c.mp4',
        sizeBytes: 5000,
        dateModifiedMs: mar2,
        mimeType: 'video/mp4',
        category: MediaCategory.videos,
        appSource: AppSource.camera,
      ),
      ScannedFile(
        id: '4',
        contentUri: null,
        path: '/storage/emulated/0/Download/d.pdf',
        name: 'd.pdf',
        sizeBytes: 900,
        dateModifiedMs: decPrev,
        mimeType: 'application/pdf',
        category: MediaCategory.documents,
        appSource: AppSource.downloads,
      ),
    ];

    final buckets = MonthGrouper.groupByMonth(files);

    expect(buckets.length, 3);
    expect(buckets[0].label, 'March 2026');
    expect(buckets[0].files.length, 2);
    expect(buckets[0].totalSizeBytes, 7500);

    expect(buckets[1].label, 'January 2026');
    expect(buckets[1].files.length, 1);
    expect(buckets[1].totalSizeBytes, 1500);

    expect(buckets[2].label, 'December 2025');
    expect(buckets[2].files.length, 1);
    expect(buckets[2].totalSizeBytes, 900);
  });
}
