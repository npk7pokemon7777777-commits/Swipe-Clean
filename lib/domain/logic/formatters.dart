import 'package:intl/intl.dart';

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  if (unitIndex == 0) return '${value.toInt()} B';
  final decimals = value >= 100 || unitIndex == 1 ? 0 : (unitIndex >= 3 ? 2 : 1);
  return '${value.toStringAsFixed(decimals)} ${units[unitIndex]}';
}

String formatDate(int epochMs) {
  if (epochMs <= 0) return 'Unknown date';
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return DateFormat('d MMM yyyy').format(dt);
}

String formatDuration(int durationMs) {
  if (durationMs <= 0) return '0:00';
  final totalSeconds = (durationMs / 1000).round();
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  final hours = minutes ~/ 60;
  final remMinutes = minutes % 60;
  if (hours > 0) {
    return '$hours:${remMinutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}
