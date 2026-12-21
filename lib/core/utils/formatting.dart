/// Formats [seconds] as `m:ss` (e.g. 65 -> "1:05").
String formatDuration(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}
