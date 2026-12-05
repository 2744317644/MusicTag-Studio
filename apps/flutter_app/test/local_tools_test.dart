import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/data/chinese_variants.dart';
import 'package:music_tag_studio/data/local_tools.dart';

void main() {
  group('filename template parser', () {
    test('parses artist and title', () {
      final fields = parseFilename(
        '%artist% - %title%',
        'Radiohead - Creep',
      );
      expect(fields['artist'], 'Radiohead');
      expect(fields['title'], 'Creep');
    });

    test('parses track, year and album', () {
      final fields = parseFilename(
        '%track% - %artist% - %title% (%year%)',
        '04 - Radiohead - Creep (1992)',
      );
      expect(fields['track'], '04');
      expect(fields['artist'], 'Radiohead');
      expect(fields['title'], 'Creep');
      expect(fields['year'], '1992');
    });

    test('returns empty when the stem does not match', () {
      expect(parseFilename('%artist% - %title%', 'untitled'), isEmpty);
    });
  });

  group('LRC helpers', () {
    test('timestamps plain lyrics and adds metadata', () {
      final lrc = buildLrc(
        lyrics: 'First line\n\nSecond line',
        title: 'Creep',
        artist: 'Radiohead',
      );
      expect(lrc, contains('[ti:Creep]'));
      expect(lrc, contains('[ar:Radiohead]'));
      expect(lrc, contains('[00:00.00]First line'));
      expect(lrc, contains('[00:00.00]Second line'));
    });

    test('keeps existing timestamps intact', () {
      const source = '[00:01.00]Hello\n[00:02.50]World';
      final lrc = buildLrc(lyrics: source, title: 'Song');
      expect(lrc, contains(source));
    });

    test('plain lyrics strips metadata and timestamps', () {
      const source = '[ti:Song]\n[ar:Artist]\n[00:01.00]Hello\n'
          '[00:02.50][00:03.00]World';
      expect(plainLyricsFromLrc(source), 'Hello\nWorld');
    });
  });

  group('Chinese variants', () {
    test('converts common traditional characters to simplified', () {
      expect(
        convertChineseVariants('後來愛樂標籤藝術專輯', toSimplified: true),
        '后来爱乐标签艺术专辑',
      );
    });

    test('converts simplified characters back to traditional', () {
      expect(
        convertChineseVariants('后来爱乐标签艺术专辑', toSimplified: false),
        '後來愛樂標籤藝術專輯',
      );
    });

    test('leaves latin and untouched characters alone', () {
      expect(
        convertChineseVariants('Radiohead - Creep', toSimplified: true),
        'Radiohead - Creep',
      );
    });
  });
}
