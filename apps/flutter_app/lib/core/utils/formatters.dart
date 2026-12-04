String formatBytes(BigInt bytes) {
  final value = bytes.toDouble();
  if (value < 1024) return '${bytes.toInt()} B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var size = value / 1024;
  var unitIndex = 0;
  while (size >= 1024 && unitIndex < units.length - 1) {
    size /= 1024;
    unitIndex++;
  }
  return '${size.toStringAsFixed(size >= 100 ? 0 : 1)} ${units[unitIndex]}';
}

String formatDuration(BigInt? milliseconds) {
  if (milliseconds == null) return '—';
  final totalSeconds = (milliseconds.toInt() / 1000).round();
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final paddedSeconds = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$paddedSeconds';
  }
  return '$minutes:$paddedSeconds';
}

String formatBitrate(int? kbps) => kbps == null ? '—' : '$kbps kbps';

String formatSampleRate(int? hz) {
  if (hz == null) return '—';
  if (hz % 1000 == 0) return '${hz ~/ 1000} kHz';
  return '${(hz / 1000).toStringAsFixed(1)} kHz';
}

String displayOrDash(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return '—';
  return trimmed;
}

String formatTrack(int? number, int? total) {
  if (number == null) return '—';
  if (total == null) return '$number';
  return '$number / $total';
}
