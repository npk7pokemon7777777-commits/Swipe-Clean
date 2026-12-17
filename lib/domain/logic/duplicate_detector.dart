import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import '../models/scanned_file.dart';

const int _sampleChunkBytes = 64 * 1024;

class DuplicateDetector {
  /// Picks the best file to keep in a duplicate/similar group:
  /// highest resolution (pixelCount), then largest sizeBytes, then oldest dateModifiedMs.
  static ScannedFile pickBestFile(List<ScannedFile> files) {
    final sorted = List<ScannedFile>.from(files)
      ..sort((a, b) {
        final pxCompare = b.pixelCount.compareTo(a.pixelCount);
        if (pxCompare != 0) return pxCompare;
        final sizeCompare = b.sizeBytes.compareTo(a.sizeBytes);
        if (sizeCompare != 0) return sizeCompare;
        return a.dateModifiedMs.compareTo(b.dateModifiedMs);
      });
    return sorted.first;
  }

  /// Computes a 64-bit difference hash (dHash) from raw encoded image bytes.
  /// Resizes to 9x8 grayscale and compares adjacent horizontal pixels.
  static int? computeDHashFromBytes(Uint8List imageBytes) {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) return null;
    final resized = img.copyResize(
      decoded,
      width: 9,
      height: 8,
      interpolation: img.Interpolation.average,
    );
    var hash = 0;
    var bit = 0;
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final left = img.getLuminance(resized.getPixel(x, y));
        final right = img.getLuminance(resized.getPixel(x + 1, y));
        if (left > right) {
          hash |= (1 << bit);
        }
        bit++;
      }
    }
    return hash;
  }

  static int hammingDistance(int a, int b) {
    var x = a ^ b;
    var count = 0;
    while (x != 0) {
      x &= (x - 1);
      count++;
    }
    return count;
  }

  /// Groups images with perceptual dHash Hamming distance <= maxDistance (default 8).
  static List<DuplicateGroup> groupSimilarByDHash(
    List<ScannedFile> files,
    Map<String, int> dHashes, {
    int maxDistance = 8,
  }) {
    final candidates = files.where((f) => dHashes.containsKey(f.id)).toList();
    final visited = <String>{};
    final groups = <DuplicateGroup>[];

    for (var i = 0; i < candidates.length; i++) {
      final seed = candidates[i];
      if (visited.contains(seed.id)) continue;
      final seedHash = dHashes[seed.id]!;
      final cluster = <ScannedFile>[seed];
      visited.add(seed.id);

      for (var j = i + 1; j < candidates.length; j++) {
        final other = candidates[j];
        if (visited.contains(other.id)) continue;
        final otherHash = dHashes[other.id]!;
        if (hammingDistance(seedHash, otherHash) <= maxDistance) {
          cluster.add(other);
          visited.add(other.id);
        }
      }

      if (cluster.length >= 2) {
        final best = pickBestFile(cluster);
        final savings = cluster
            .where((f) => f.id != best.id)
            .fold<int>(0, (sum, f) => sum + f.sizeBytes);
        groups.add(
          DuplicateGroup(
            id: 'sim_${best.id}',
            isExact: false,
            files: cluster,
            bestFileId: best.id,
            potentialSavingsBytes: savings,
          ),
        );
      }
    }

    groups.sort((a, b) => b.potentialSavingsBytes.compareTo(a.potentialSavingsBytes));
    return groups;
  }

  /// Pure hash grouping helper (used both by isolate scanner and unit tests).
  static List<DuplicateGroup> groupByExactHashMap(
    List<ScannedFile> files,
    Map<String, String> hashes,
  ) {
    final byHash = <String, List<ScannedFile>>{};
    for (final file in files) {
      final h = hashes[file.id];
      if (h == null) continue;
      byHash.putIfAbsent(h, () => []).add(file);
    }

    final groups = <DuplicateGroup>[];
    for (final entry in byHash.entries) {
      if (entry.value.length < 2) continue;
      final best = pickBestFile(entry.value);
      final savings = entry.value
          .where((f) => f.id != best.id)
          .fold<int>(0, (sum, f) => sum + f.sizeBytes);
      groups.add(
        DuplicateGroup(
          id: 'dup_${entry.key}',
          isExact: true,
          files: entry.value,
          bestFileId: best.id,
          potentialSavingsBytes: savings,
        ),
      );
    }
    groups.sort((a, b) => b.potentialSavingsBytes.compareTo(a.potentialSavingsBytes));
    return groups;
  }

  /// Runs exact duplicate detection in a background Dart Isolate:
  /// 1) Group by sizeBytes (>0)
  /// 2) Compute SHA-1 of first 64 KB + last 64 KB
  /// 3) Compute full file SHA-1 only for partial-hash collisions
  static Future<List<DuplicateGroup>> findExactDuplicatesInIsolate(
    List<ScannedFile> files,
  ) async {
    return Isolate.run(() async {
      final bySize = <int, List<ScannedFile>>{};
      for (final file in files) {
        if (file.sizeBytes <= 0 || file.path.isEmpty) continue;
        bySize.putIfAbsent(file.sizeBytes, () => []).add(file);
      }

      final partialBuckets = <String, List<ScannedFile>>{};
      for (final entry in bySize.entries) {
        if (entry.value.length < 2) continue;
        for (final file in entry.value) {
          final partial = await _partialSha1(file.path, file.sizeBytes);
          if (partial == null) continue;
          final key = '${file.sizeBytes}_$partial';
          partialBuckets.putIfAbsent(key, () => []).add(file);
        }
      }

      final fullHashes = <String, String>{};
      final candidates = <ScannedFile>[];
      for (final entry in partialBuckets.entries) {
        if (entry.value.length < 2) continue;
        for (final file in entry.value) {
          final full = await _fullSha1(file.path);
          if (full != null) {
            fullHashes[file.id] = full;
            candidates.add(file);
          }
        }
      }

      return groupByExactHashMap(candidates, fullHashes);
    });
  }

  static Future<String?> _partialSha1(String path, int sizeBytes) async {
    try {
      final f = File(path);
      if (!await f.exists()) return null;
      final raf = await f.open();
      try {
        final headLen = sizeBytes < _sampleChunkBytes ? sizeBytes : _sampleChunkBytes;
        final head = await raf.read(headLen);
        if (sizeBytes <= _sampleChunkBytes * 2) {
          return sha1.convert(head).toString();
        }
        await raf.setPosition(sizeBytes - _sampleChunkBytes);
        final tail = await raf.read(_sampleChunkBytes);
        final combined = BytesBuilder(copy: false)
          ..add(head)
          ..add(tail);
        return sha1.convert(combined.toBytes()).toString();
      } finally {
        await raf.close();
      }
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _fullSha1(String path) async {
    try {
      final f = File(path);
      if (!await f.exists()) return null;
      final digest = await sha1.bind(f.openRead()).first;
      return digest.toString();
    } catch (_) {
      return null;
    }
  }
}
