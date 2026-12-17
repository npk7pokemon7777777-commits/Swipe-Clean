import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:swipeclean/domain/logic/duplicate_detector.dart';
import 'package:swipeclean/domain/models/scanned_file.dart';

void main() {
  test('findExactDuplicatesInIsolate detects identical files and ignores same-size different-content files', () async {
    final tmpDir = await Directory.systemTemp.createTemp('swipeclean_dup_test_');
    try {
      final f1 = File('${tmpDir.path}/a.bin');
      final f2 = File('${tmpDir.path}/b.bin');
      final f3 = File('${tmpDir.path}/c.bin');

      final sharedBytes = Uint8List.fromList(List.generate(200000, (i) => i % 251));
      final differentMiddle = Uint8List.fromList(sharedBytes)..[100000] = 99;

      await f1.writeAsBytes(sharedBytes);
      await f2.writeAsBytes(sharedBytes);
      await f3.writeAsBytes(differentMiddle);

      final scanned = [
        ScannedFile(
          id: '1',
          contentUri: null,
          path: f1.path,
          name: 'a.bin',
          sizeBytes: sharedBytes.length,
          dateModifiedMs: 1000,
          mimeType: 'application/octet-stream',
          category: MediaCategory.others,
          appSource: AppSource.others,
          isMediaStore: false,
        ),
        ScannedFile(
          id: '2',
          contentUri: null,
          path: f2.path,
          name: 'b.bin',
          sizeBytes: sharedBytes.length,
          dateModifiedMs: 2000,
          mimeType: 'application/octet-stream',
          category: MediaCategory.others,
          appSource: AppSource.others,
          isMediaStore: false,
        ),
        ScannedFile(
          id: '3',
          contentUri: null,
          path: f3.path,
          name: 'c.bin',
          sizeBytes: differentMiddle.length,
          dateModifiedMs: 3000,
          mimeType: 'application/octet-stream',
          category: MediaCategory.others,
          appSource: AppSource.others,
          isMediaStore: false,
        ),
      ];

      final groups = await DuplicateDetector.findExactDuplicatesInIsolate(scanned);
      expect(groups.length, 1);
      expect(groups.first.files.map((e) => e.id).toList(), ['1', '2']);
      expect(groups.first.bestFileId, '1'); // Oldest tie-breaker
    } finally {
      await tmpDir.delete(recursive: true);
    }
  });

  test('groupSimilarByDHash groups images within Hamming distance <= 8 and picks highest resolution', () {
    final files = [
      const ScannedFile(
        id: 'low_res',
        contentUri: null,
        path: '/a.jpg',
        name: 'a.jpg',
        sizeBytes: 500000,
        dateModifiedMs: 1000,
        mimeType: 'image/jpeg',
        category: MediaCategory.photos,
        appSource: AppSource.camera,
        width: 1000,
        height: 1000,
      ),
      const ScannedFile(
        id: 'high_res',
        contentUri: null,
        path: '/b.jpg',
        name: 'b.jpg',
        sizeBytes: 900000,
        dateModifiedMs: 2000,
        mimeType: 'image/jpeg',
        category: MediaCategory.photos,
        appSource: AppSource.camera,
        width: 4000,
        height: 3000,
      ),
      const ScannedFile(
        id: 'unrelated',
        contentUri: null,
        path: '/c.jpg',
        name: 'c.jpg',
        sizeBytes: 700000,
        dateModifiedMs: 2000,
        mimeType: 'image/jpeg',
        category: MediaCategory.photos,
        appSource: AppSource.camera,
        width: 2000,
        height: 2000,
      ),
    ];

    final dHashes = {
      'low_res': 0x0000FFFF0000FFFF,
      'high_res': 0x0000FFFF0000FFFC, // Hamming distance = 2
      'unrelated': 0xFFFF0000FFFF0000, // Hamming distance = 64
    };

    final groups = DuplicateDetector.groupSimilarByDHash(files, dHashes);
    expect(groups.length, 1);
    expect(groups.first.bestFileId, 'high_res');
    expect(groups.first.potentialSavingsBytes, 500000);
  });
}
