import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_mobile/models/asr_models.dart';
import 'package:tinyasr_mobile/services/export_service.dart';

void main() {
  test('SRT export groups words and formats timestamps cleanly', () {
    const words = [
      TranscriptWord(text: 'مرحباً', start: 0.25, end: 0.70),
      TranscriptWord(text: 'بكم.', start: 0.75, end: 1.20),
      TranscriptWord(text: 'هذا', start: 2.10, end: 2.40),
      TranscriptWord(text: 'اختبار', start: 2.45, end: 3.10),
    ];

    final srt = ExportService.buildSrt(words);
    expect(srt, contains('00:00:00,250 --> 00:00:01,200'));
    expect(srt, contains('مرحباً بكم.'));
    expect(srt, contains('00:00:02,100 --> 00:00:03,100'));
    expect(srt, contains('هذا اختبار'));

    final wordSrt = ExportService.buildSrt(words, wordByWord: true);
    expect(wordSrt, contains('1\n00:00:00,250 --> 00:00:00,700\nمرحباً'));
    expect(wordSrt, contains('4\n00:00:02,450 --> 00:00:03,100\nاختبار'));
  });

  test('Arabic model pack includes standard Arabic plus 11 dialects', () {
    final ar = findModelPack('ar.tzf');
    expect(ar.languages.length, 12);
    expect(ar.languages.any((l) => l.code == 'ar-EG'), isTrue);
    expect(ar.languages.any((l) => l.code == 'ar-Levantine'), isTrue);
    expect(ar.languages.any((l) => l.code == 'ar-Gulf'), isTrue);
  });

  test('TXT export handles timestamps and paragraph breaks', () {
    const words = [
      TranscriptWord(text: 'السطر', start: 0.0, end: 0.5),
      TranscriptWord(text: 'الأول.', start: 0.5, end: 1.0),
      TranscriptWord(text: '\n\n', start: 1.0, end: 1.0, join: true),
      TranscriptWord(text: 'الفقرة', start: 2.0, end: 2.5),
      TranscriptWord(text: 'الثانية.', start: 2.5, end: 3.0),
    ];

    final plain = ExportService.buildTxt(words);
    expect(plain, contains('السطر الأول.\n\nالفقرة الثانية.'));

    final timed = ExportService.buildTxt(words, includeTimestamps: true);
    expect(timed, contains('[00:00] السطر الأول.'));
    expect(timed, contains('[00:02] الفقرة الثانية.'));
  });
}
