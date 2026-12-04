import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/core/utils/formatters.dart';

void main() {
  group('formatBytes', () {
    test('formats byte and unit boundaries', () {
      expect(formatBytes(BigInt.zero), '0 B');
      expect(formatBytes(BigInt.from(512)), '512 B');
      expect(formatBytes(BigInt.from(1536)), '1.5 KB');
      expect(formatBytes(BigInt.from(1048576)), '1.0 MB');
      expect(formatBytes(BigInt.from(157286400)), '150 MB');
    });
  });

  group('formatDuration', () {
    test('handles null, minutes and hours', () {
      expect(formatDuration(null), '—');
      expect(formatDuration(BigInt.from(65000)), '1:05');
      expect(formatDuration(BigInt.from(3723000)), '1:02:03');
    });
  });

  test('formats bitrate and sample rate', () {
    expect(formatBitrate(null), '—');
    expect(formatBitrate(320), '320 kbps');
    expect(formatSampleRate(44100), '44.1 kHz');
    expect(formatSampleRate(48000), '48 kHz');
  });

  test('formats track numbers and empty strings', () {
    expect(formatTrack(null, 10), '—');
    expect(formatTrack(4, null), '4');
    expect(formatTrack(4, 12), '4 / 12');
    expect(displayOrDash(null), '—');
    expect(displayOrDash('   '), '—');
    expect(displayOrDash(' kept '), 'kept');
  });
}
