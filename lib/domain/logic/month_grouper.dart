import 'package:intl/intl.dart';
import '../models/scanned_file.dart';

class MonthBucket {
  const MonthBucket({
    required this.key,
    required this.label,
    required this.year,
    required this.month,
    required this.files,
    required this.totalSizeBytes,
  });

  final String key;
  final String label;
  final int year;
  final int month;
  final List<ScannedFile> files;
  final int totalSizeBytes;
}

class MonthGrouper {
  static final _labelFormat = DateFormat('MMMM yyyy');

  static List<MonthBucket> groupByMonth(List<ScannedFile> files) {
    final buckets = <String, List<ScannedFile>>{};
    final sizes = <String, int>{};
    final dates = <String, DateTime>{};

    for (final file in files) {
      final dt = DateTime.fromMillisecondsSinceEpoch(
        file.dateModifiedMs > 0 ? file.dateModifiedMs : 0,
      );
      final key = '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';
      buckets.putIfAbsent(key, () => []).add(file);
      sizes[key] = (sizes[key] ?? 0) + file.sizeBytes;
      dates.putIfAbsent(key, () => DateTime(dt.year, dt.month));
    }

    final keys = buckets.keys.toList()..sort((a, b) => b.compareTo(a)); // Newest first

    return keys.map((key) {
      final dt = dates[key]!;
      return MonthBucket(
        key: key,
        label: _labelFormat.format(dt),
        year: dt.year,
        month: dt.month,
        files: buckets[key]!,
        totalSizeBytes: sizes[key] ?? 0,
      );
    }).toList();
  }
}
