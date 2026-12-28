class TinyAsrLanguage {
  final String code;
  final String labelAr;
  final String labelEn;

  const TinyAsrLanguage({
    required this.code,
    required this.labelAr,
    required this.labelEn,
  });
}

class TinyAsrModelPack {
  final String file;
  final String titleAr;
  final String titleEn;
  final double sizeMb;
  final List<TinyAsrLanguage> languages;
  final bool featured;
  final bool supportsAutoDetect;

  const TinyAsrModelPack({
    required this.file,
    required this.titleAr,
    required this.titleEn,
    required this.sizeMb,
    required this.languages,
    this.featured = false,
    this.supportsAutoDetect = true,
  });

  String get gzFileName => '$file.gz';
}

class SupportModelFile {
  final String file;
  final String titleAr;
  final String descriptionAr;
  final double sizeMb;
  final bool requiredForAsr;

  const SupportModelFile({
    required this.file,
    required this.titleAr,
    required this.descriptionAr,
    required this.sizeMb,
    this.requiredForAsr = false,
  });

  String get gzFileName => '$file.gz';
}

const SupportModelFile kSileroVadModel = SupportModelFile(
  file: 'silero_vad.onnx',
  titleAr: 'كاشف الكلام (Silero VAD)',
  descriptionAr: 'يفصل الصوت البشري عن الصمت والضوضاء والموسيقى',
  sizeMb: 1.9,
  requiredForAsr: true,
);

const SupportModelFile kTinyParModel = SupportModelFile(
  file: 'tinypar.tpar',
  titleAr: 'مقسّم الفقرات (tinypar)',
  descriptionAr: 'ينظم النصوص الطويلة تلقائياً في فقرات وأسطر مريحة للقراءة',
  sizeMb: 0.7,
);

const SupportModelFile kTinyLidModel = SupportModelFile(
  file: 'tinylid.bin',
  titleAr: 'كاشف اللغة التلقائي (tinylid)',
  descriptionAr: 'يحدد اللغة المنطوقة تلقائياً لـ 78 لغة',
  sizeMb: 3.9,
);

const List<SupportModelFile> kSupportModels = [
  kSileroVadModel,
  kTinyParModel,
  kTinyLidModel,
];

const List<TinyAsrModelPack> kTinyAsrModels = [
  TinyAsrModelPack(
    file: 'ar.tzf',
    titleAr: 'العربية (الفصحى + 11 لهجة)',
    titleEn: 'Arabic (standard + 11 dialects)',
    sizeMb: 31.3,
    featured: true,
    supportsAutoDetect: false,
    languages: [
      TinyAsrLanguage(code: 'ar', labelAr: 'الفصحى', labelEn: 'Standard Arabic'),
      TinyAsrLanguage(code: 'ar-EG', labelAr: 'المصرية', labelEn: 'Egyptian'),
      TinyAsrLanguage(code: 'ar-Levantine', labelAr: 'الشامية', labelEn: 'Levantine'),
      TinyAsrLanguage(code: 'ar-Gulf', labelAr: 'الخليجية', labelEn: 'Gulf'),
      TinyAsrLanguage(code: 'ar-IQ', labelAr: 'العراقية', labelEn: 'Iraqi'),
      TinyAsrLanguage(code: 'ar-MA', labelAr: 'المغربية', labelEn: 'Moroccan'),
      TinyAsrLanguage(code: 'ar-DZ', labelAr: 'الجزائرية', labelEn: 'Algerian'),
      TinyAsrLanguage(code: 'ar-TN', labelAr: 'التونسية', labelEn: 'Tunisian'),
      TinyAsrLanguage(code: 'ar-LY', labelAr: 'الليبية', labelEn: 'Libyan'),
      TinyAsrLanguage(code: 'ar-SD', labelAr: 'السودانية', labelEn: 'Sudanese'),
      TinyAsrLanguage(code: 'ar-YE', labelAr: 'اليمنية', labelEn: 'Yemeni'),
      TinyAsrLanguage(code: 'ar-MR', labelAr: 'الموريتانية', labelEn: 'Mauritanian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'en-ru-uk.tzf',
    titleAr: 'الإنجليزية، الروسية، الأوكرانية',
    titleEn: 'English, Russian, Ukrainian',
    sizeMb: 33.4,
    featured: true,
    languages: [
      TinyAsrLanguage(code: 'en', labelAr: 'الإنجليزية', labelEn: 'English'),
      TinyAsrLanguage(code: 'ru', labelAr: 'الروسية', labelEn: 'Russian'),
      TinyAsrLanguage(code: 'uk', labelAr: 'الأوكرانية', labelEn: 'Ukrainian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'fr-de.tzf',
    titleAr: 'الفرنسية، الألمانية',
    titleEn: 'French, German',
    sizeMb: 32.3,
    languages: [
      TinyAsrLanguage(code: 'fr', labelAr: 'الفرنسية', labelEn: 'French'),
      TinyAsrLanguage(code: 'de', labelAr: 'الألمانية', labelEn: 'German'),
    ],
  ),
  TinyAsrModelPack(
    file: 'en-es-it-pt.tzf',
    titleAr: 'الإسبانية، الإيطالية، البرتغالية',
    titleEn: 'Spanish, Italian, Portuguese',
    sizeMb: 32.2,
    languages: [
      TinyAsrLanguage(code: 'es', labelAr: 'الإسبانية', labelEn: 'Spanish'),
      TinyAsrLanguage(code: 'it', labelAr: 'الإيطالية', labelEn: 'Italian'),
      TinyAsrLanguage(code: 'pt', labelAr: 'البرتغالية', labelEn: 'Portuguese'),
    ],
  ),
  TinyAsrModelPack(
    file: 'tr-az.tzf',
    titleAr: 'التركية، الأذربيجانية',
    titleEn: 'Turkish, Azerbaijani',
    sizeMb: 31.3,
    languages: [
      TinyAsrLanguage(code: 'tr', labelAr: 'التركية', labelEn: 'Turkish'),
      TinyAsrLanguage(code: 'az', labelAr: 'الأذربيجانية', labelEn: 'Azerbaijani'),
    ],
  ),
  TinyAsrModelPack(
    file: 'fa.tzf',
    titleAr: 'الفارسية',
    titleEn: 'Persian',
    sizeMb: 35.8,
    languages: [
      TinyAsrLanguage(code: 'fa', labelAr: 'الفارسية', labelEn: 'Persian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'ku.tzf',
    titleAr: 'الكردية (الكرمانجية، السورانية)',
    titleEn: 'Kurdish (Kurmanji, Sorani)',
    sizeMb: 35.1,
    languages: [
      TinyAsrLanguage(code: 'ku-Kurmanji', labelAr: 'الكرمانجية', labelEn: 'Kurmanji'),
      TinyAsrLanguage(code: 'ku-Sorani', labelAr: 'السورانية', labelEn: 'Sorani'),
    ],
  ),
  TinyAsrModelPack(
    file: 'hi-mr-ur.tzf',
    titleAr: 'الهندية، الماراثية، الأردية',
    titleEn: 'Hindi, Marathi, Urdu',
    sizeMb: 31.8,
    languages: [
      TinyAsrLanguage(code: 'ur', labelAr: 'الأردية', labelEn: 'Urdu'),
      TinyAsrLanguage(code: 'hi', labelAr: 'الهندية', labelEn: 'Hindi'),
      TinyAsrLanguage(code: 'mr', labelAr: 'الماراثية', labelEn: 'Marathi'),
    ],
  ),
  TinyAsrModelPack(
    file: 'id-ms.tzf',
    titleAr: 'الإندونيسية، الملايوية',
    titleEn: 'Indonesian, Malay',
    sizeMb: 31.3,
    languages: [
      TinyAsrLanguage(code: 'id', labelAr: 'الإندونيسية', labelEn: 'Indonesian'),
      TinyAsrLanguage(code: 'ms', labelAr: 'الملايوية', labelEn: 'Malay'),
    ],
  ),
  TinyAsrModelPack(
    file: 'zh.tzf',
    titleAr: 'الصينية (المبسطة، التقليدية)',
    titleEn: 'Chinese (Simplified, Traditional)',
    sizeMb: 37.2,
    languages: [
      TinyAsrLanguage(code: 'zh-Hans', labelAr: 'المبسطة', labelEn: 'Simplified'),
      TinyAsrLanguage(code: 'zh-Hant', labelAr: 'التقليدية', labelEn: 'Traditional'),
    ],
  ),
  TinyAsrModelPack(
    file: 'ja.tzf',
    titleAr: 'اليابانية',
    titleEn: 'Japanese',
    sizeMb: 37.0,
    languages: [
      TinyAsrLanguage(code: 'ja', labelAr: 'قياسية', labelEn: 'Standard'),
      TinyAsrLanguage(code: 'ja-Hira', labelAr: 'هيراغانا', labelEn: 'Hiragana'),
      TinyAsrLanguage(code: 'ja-Kana', labelAr: 'كاتاكانا', labelEn: 'Katakana'),
    ],
  ),
  TinyAsrModelPack(
    file: 'ko.tzf',
    titleAr: 'الكورية',
    titleEn: 'Korean',
    sizeMb: 36.0,
    languages: [
      TinyAsrLanguage(code: 'ko', labelAr: 'الكورية', labelEn: 'Korean'),
    ],
  ),
  TinyAsrModelPack(
    file: 'vi.tzf',
    titleAr: 'الفيتنامية',
    titleEn: 'Vietnamese',
    sizeMb: 35.1,
    languages: [
      TinyAsrLanguage(code: 'vi', labelAr: 'الفيتنامية', labelEn: 'Vietnamese'),
    ],
  ),
  TinyAsrModelPack(
    file: 'uz.tzf',
    titleAr: 'الأوزبكية',
    titleEn: 'Uzbek',
    sizeMb: 34.2,
    languages: [
      TinyAsrLanguage(code: 'uz-Latn', labelAr: 'لاتينية', labelEn: 'Latin'),
      TinyAsrLanguage(code: 'uz-Cyrl', labelAr: 'سيريلية', labelEn: 'Cyrillic'),
      TinyAsrLanguage(code: 'uz-Latin-Russian', labelAr: 'مختلطة', labelEn: 'Mixed'),
    ],
  ),
  TinyAsrModelPack(
    file: 'pl-cs-sk.tzf',
    titleAr: 'البولندية، التشيكية، السلوفاكية',
    titleEn: 'Polish, Czech, Slovak',
    sizeMb: 31.8,
    languages: [
      TinyAsrLanguage(code: 'pl', labelAr: 'البولندية', labelEn: 'Polish'),
      TinyAsrLanguage(code: 'cs', labelAr: 'التشيكية', labelEn: 'Czech'),
      TinyAsrLanguage(code: 'sk', labelAr: 'السلوفاكية', labelEn: 'Slovak'),
    ],
  ),
  TinyAsrModelPack(
    file: 'nl-sv-no-da-is-af.tzf',
    titleAr: 'الهولندية، السويدية، النرويجية، الدنماركية، الآيسلندية، الأفريقانية',
    titleEn: 'Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans',
    sizeMb: 36.5,
    languages: [
      TinyAsrLanguage(code: 'nl', labelAr: 'الهولندية', labelEn: 'Dutch'),
      TinyAsrLanguage(code: 'sv', labelAr: 'السويدية', labelEn: 'Swedish'),
      TinyAsrLanguage(code: 'no-Bokmål', labelAr: 'النرويجية (بوكمال)', labelEn: 'Norwegian Bokmål'),
      TinyAsrLanguage(code: 'no-Nynorsk', labelAr: 'النرويجية (نينورسك)', labelEn: 'Norwegian Nynorsk'),
      TinyAsrLanguage(code: 'da', labelAr: 'الدنماركية', labelEn: 'Danish'),
      TinyAsrLanguage(code: 'is', labelAr: 'الآيسلندية', labelEn: 'Icelandic'),
      TinyAsrLanguage(code: 'af', labelAr: 'الأفريقانية', labelEn: 'Afrikaans'),
    ],
  ),
  TinyAsrModelPack(
    file: 'bg-sr-hr-bs-sl-mk.tzf',
    titleAr: 'البلغارية، الصربية، الكرواتية، البوسنية، السلوفينية، المقدونية',
    titleEn: 'Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian',
    sizeMb: 35.8,
    languages: [
      TinyAsrLanguage(code: 'bg', labelAr: 'البلغارية', labelEn: 'Bulgarian'),
      TinyAsrLanguage(code: 'sr', labelAr: 'الصربية (سيريلية)', labelEn: 'Serbian Cyrillic'),
      TinyAsrLanguage(code: 'sr_latn', labelAr: 'الصربية (لاتينية)', labelEn: 'Serbian Latin'),
      TinyAsrLanguage(code: 'hr', labelAr: 'الكرواتية', labelEn: 'Croatian'),
      TinyAsrLanguage(code: 'bs', labelAr: 'البوسنية', labelEn: 'Bosnian'),
      TinyAsrLanguage(code: 'sl', labelAr: 'السلوفينية', labelEn: 'Slovenian'),
      TinyAsrLanguage(code: 'mk', labelAr: 'المقدونية', labelEn: 'Macedonian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'he.tzf',
    titleAr: 'العبرية',
    titleEn: 'Hebrew',
    sizeMb: 36.1,
    languages: [
      TinyAsrLanguage(code: 'he', labelAr: 'العبرية', labelEn: 'Hebrew'),
    ],
  ),
  TinyAsrModelPack(
    file: 'el.tzf',
    titleAr: 'اليونانية',
    titleEn: 'Greek',
    sizeMb: 34.2,
    languages: [
      TinyAsrLanguage(code: 'el', labelAr: 'اليونانية', labelEn: 'Greek'),
    ],
  ),
  TinyAsrModelPack(
    file: 'ro-sq.tzf',
    titleAr: 'الرومانية، الألبانية',
    titleEn: 'Romanian, Albanian',
    sizeMb: 35.1,
    languages: [
      TinyAsrLanguage(code: 'ro', labelAr: 'الرومانية', labelEn: 'Romanian'),
      TinyAsrLanguage(code: 'sq', labelAr: 'الألبانية', labelEn: 'Albanian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'hu-fi-et.tzf',
    titleAr: 'المجرية، الفنلندية، الإستونية',
    titleEn: 'Hungarian, Finnish, Estonian',
    sizeMb: 36.2,
    languages: [
      TinyAsrLanguage(code: 'hu', labelAr: 'المجرية', labelEn: 'Hungarian'),
      TinyAsrLanguage(code: 'fi', labelAr: 'الفنلندية', labelEn: 'Finnish'),
      TinyAsrLanguage(code: 'et', labelAr: 'الإستونية', labelEn: 'Estonian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'bn.tzf',
    titleAr: 'البنغالية',
    titleEn: 'Bengali',
    sizeMb: 34.2,
    supportsAutoDetect: false,
    languages: [
      TinyAsrLanguage(code: 'bn', labelAr: 'البنغالية', labelEn: 'Bengali'),
    ],
  ),
  TinyAsrModelPack(
    file: 'th-lo.tzf',
    titleAr: 'التايلاندية، اللاوية',
    titleEn: 'Thai, Lao',
    sizeMb: 35.1,
    languages: [
      TinyAsrLanguage(code: 'th', labelAr: 'التايلاندية', labelEn: 'Thai'),
      TinyAsrLanguage(code: 'lo', labelAr: 'اللاوية', labelEn: 'Lao'),
    ],
  ),
  TinyAsrModelPack(
    file: 'kk-ky.tzf',
    titleAr: 'الكازاخية، القيرغيزية',
    titleEn: 'Kazakh, Kyrgyz',
    sizeMb: 36.0,
    languages: [
      TinyAsrLanguage(code: 'kk', labelAr: 'الكازاخية', labelEn: 'Kazakh'),
      TinyAsrLanguage(code: 'ky', labelAr: 'القيرغيزية', labelEn: 'Kyrgyz'),
    ],
  ),
  TinyAsrModelPack(
    file: 'gu-bn-pa-si-or-as.tzf',
    titleAr: 'الغوجاراتية، البنغالية، البنجابية، السنهالية، الأودية، الآسامية',
    titleEn: 'Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese',
    sizeMb: 36.5,
    languages: [
      TinyAsrLanguage(code: 'gu', labelAr: 'الغوجاراتية', labelEn: 'Gujarati'),
      TinyAsrLanguage(code: 'bn', labelAr: 'البنغالية', labelEn: 'Bengali'),
      TinyAsrLanguage(code: 'pa', labelAr: 'البنجابية', labelEn: 'Punjabi'),
      TinyAsrLanguage(code: 'si', labelAr: 'السنهالية', labelEn: 'Sinhala'),
      TinyAsrLanguage(code: 'or', labelAr: 'الأودية', labelEn: 'Odia'),
      TinyAsrLanguage(code: 'as', labelAr: 'الآسامية', labelEn: 'Assamese'),
    ],
  ),
  TinyAsrModelPack(
    file: 'ta-te-kn-ml.tzf',
    titleAr: 'التاميلية، التيلوغوية، الكنادية، المالايالامية',
    titleEn: 'Tamil, Telugu, Kannada, Malayalam',
    sizeMb: 37.0,
    languages: [
      TinyAsrLanguage(code: 'ta', labelAr: 'التاميلية', labelEn: 'Tamil'),
      TinyAsrLanguage(code: 'te', labelAr: 'التيلوغوية', labelEn: 'Telugu'),
      TinyAsrLanguage(code: 'kn', labelAr: 'الكنادية', labelEn: 'Kannada'),
      TinyAsrLanguage(code: 'ml', labelAr: 'المالايالامية', labelEn: 'Malayalam'),
    ],
  ),
  TinyAsrModelPack(
    file: 'ka-hy.tzf',
    titleAr: 'الجورجية، الأرمنية',
    titleEn: 'Georgian, Armenian',
    sizeMb: 35.1,
    languages: [
      TinyAsrLanguage(code: 'ka', labelAr: 'الجورجية', labelEn: 'Georgian'),
      TinyAsrLanguage(code: 'hy', labelAr: 'الأرمنية', labelEn: 'Armenian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'lt-lv.tzf',
    titleAr: 'الليتوانية، اللاتفية',
    titleEn: 'Lithuanian, Latvian',
    sizeMb: 35.1,
    languages: [
      TinyAsrLanguage(code: 'lt', labelAr: 'الليتوانية', labelEn: 'Lithuanian'),
      TinyAsrLanguage(code: 'lv', labelAr: 'اللاتفية', labelEn: 'Latvian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'tt-ba.tzf',
    titleAr: 'التتارية، الباشكيرية',
    titleEn: 'Tatar, Bashkir',
    sizeMb: 36.0,
    languages: [
      TinyAsrLanguage(code: 'tt', labelAr: 'التتارية', labelEn: 'Tatar'),
      TinyAsrLanguage(code: 'ba', labelAr: 'الباشكيرية', labelEn: 'Bashkir'),
    ],
  ),
  TinyAsrModelPack(
    file: 'yue.tzf',
    titleAr: 'الكانتونية',
    titleEn: 'Cantonese',
    sizeMb: 37.9,
    supportsAutoDetect: false,
    languages: [
      TinyAsrLanguage(code: 'yue', labelAr: 'الكانتونية', labelEn: 'Cantonese'),
    ],
  ),
  TinyAsrModelPack(
    file: 'en-km.tzf',
    titleAr: 'الخميرية',
    titleEn: 'Khmer',
    sizeMb: 30.1,
    languages: [
      TinyAsrLanguage(code: 'km', labelAr: 'الخميرية', labelEn: 'Khmer'),
    ],
  ),
  TinyAsrModelPack(
    file: 'my.tzf',
    titleAr: 'البورمية',
    titleEn: 'Burmese',
    sizeMb: 34.2,
    supportsAutoDetect: false,
    languages: [
      TinyAsrLanguage(code: 'my', labelAr: 'البورمية', labelEn: 'Burmese'),
    ],
  ),
  TinyAsrModelPack(
    file: 'am.tzf',
    titleAr: 'الأمهرية',
    titleEn: 'Amharic',
    sizeMb: 35.0,
    supportsAutoDetect: false,
    languages: [
      TinyAsrLanguage(code: 'am', labelAr: 'الأمهرية', labelEn: 'Amharic'),
    ],
  ),
  TinyAsrModelPack(
    file: 'be.tzf',
    titleAr: 'البيلاروسية',
    titleEn: 'Belarusian',
    sizeMb: 35.1,
    supportsAutoDetect: false,
    languages: [
      TinyAsrLanguage(code: 'be', labelAr: 'البيلاروسية', labelEn: 'Belarusian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'mn.tzf',
    titleAr: 'المنغولية',
    titleEn: 'Mongolian',
    sizeMb: 35.0,
    languages: [
      TinyAsrLanguage(code: 'mn', labelAr: 'المنغولية', labelEn: 'Mongolian'),
    ],
  ),
  TinyAsrModelPack(
    file: 'tg.tzf',
    titleAr: 'الطاجيكية',
    titleEn: 'Tajik',
    sizeMb: 35.0,
    languages: [
      TinyAsrLanguage(code: 'tg', labelAr: 'الطاجيكية', labelEn: 'Tajik'),
    ],
  ),
  TinyAsrModelPack(
    file: 'tk.tzf',
    titleAr: 'التركمانية',
    titleEn: 'Turkmen',
    sizeMb: 35.0,
    languages: [
      TinyAsrLanguage(code: 'tk', labelAr: 'التركمانية', labelEn: 'Turkmen'),
    ],
  ),
];

TinyAsrModelPack findModelPack(String file) {
  return kTinyAsrModels.firstWhere(
    (m) => m.file == file,
    orElse: () => kTinyAsrModels.first,
  );
}

String findLanguageLabelAr(String code) {
  for (final pack in kTinyAsrModels) {
    for (final lang in pack.languages) {
      if (lang.code.toLowerCase() == code.toLowerCase()) {
        if (pack.file == 'ar.tzf') {
          return 'العربية • ${lang.labelAr}';
        }
        return lang.labelAr;
      }
    }
  }
  return code;
}

class TranscriptWord {
  final String text;
  final double start;
  final double end;
  final bool join;

  const TranscriptWord({
    required this.text,
    required this.start,
    required this.end,
    this.join = false,
  });

  factory TranscriptWord.fromJson(Map<String, dynamic> json) {
    return TranscriptWord(
      text: (json['text'] as String?) ?? '',
      start: ((json['start'] as num?) ?? 0).toDouble(),
      end: ((json['end'] as num?) ?? 0).toDouble(),
      join: (json['join'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'text': text,
        'start': start,
        'end': end,
        if (join) 'join': true,
      };
}

String joinTranscriptWords(List<TranscriptWord> words) {
  final sb = StringBuffer();
  bool lineStart = true;
  for (final w in words) {
    final t = w.text;
    if (t.isEmpty) continue;
    if (t == '\n' || t == '\n\n') {
      sb.write(t);
      lineStart = true;
      continue;
    }
    if (!lineStart && !w.join) {
      sb.write(' ');
    }
    sb.write(t);
    lineStart = false;
  }
  return sb.toString().trim();
}

enum TranscriptSourceType { mic, audioFile, videoFile }

class TranscriptRecord {
  final String id;
  final String title;
  final String modelFile;
  final String languageCode;
  final DateTime createdAt;
  final double durationSeconds;
  final TranscriptSourceType sourceType;
  final List<TranscriptWord> words;
  final String fullText;

  const TranscriptRecord({
    required this.id,
    required this.title,
    required this.modelFile,
    required this.languageCode,
    required this.createdAt,
    required this.durationSeconds,
    required this.sourceType,
    required this.words,
    required this.fullText,
  });

  int get wordCount =>
      words.where((w) => w.text.trim().isNotEmpty && w.text != '\n' && w.text != '\n\n').length;

  factory TranscriptRecord.fromJson(Map<String, dynamic> json) {
    final rawWords = (json['words'] as List<dynamic>?) ?? const [];
    final words = rawWords
        .whereType<Map<String, dynamic>>()
        .map(TranscriptWord.fromJson)
        .toList();
    return TranscriptRecord(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'تسجيل',
      modelFile: (json['modelFile'] as String?) ?? 'ar.tzf',
      languageCode: (json['languageCode'] as String?) ?? 'ar',
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? DateTime.now(),
      durationSeconds: ((json['durationSeconds'] as num?) ?? 0).toDouble(),
      sourceType: TranscriptSourceType.values.firstWhere(
        (e) => e.name == json['sourceType'],
        orElse: () => TranscriptSourceType.mic,
      ),
      words: words,
      fullText: (json['fullText'] as String?) ?? joinTranscriptWords(words),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'modelFile': modelFile,
        'languageCode': languageCode,
        'createdAt': createdAt.toIso8601String(),
        'durationSeconds': durationSeconds,
        'sourceType': sourceType.name,
        'words': words.map((w) => w.toJson()).toList(),
        'fullText': fullText,
      };
}

class AsrSettings {
  final String selectedModelFile;
  final String selectedLangCode;
  final int threads;
  final int beamWidth;
  final bool enableParagraphs;
  final bool autoCopyOnFinish;
  final bool wordByWordSrt;
  final bool includeTimestampsInTxt;

  const AsrSettings({
    this.selectedModelFile = 'ar.tzf',
    this.selectedLangCode = 'ar',
    this.threads = 2,
    this.beamWidth = 4,
    this.enableParagraphs = true,
    this.autoCopyOnFinish = false,
    this.wordByWordSrt = false,
    this.includeTimestampsInTxt = false,
  });

  AsrSettings copyWith({
    String? selectedModelFile,
    String? selectedLangCode,
    int? threads,
    int? beamWidth,
    bool? enableParagraphs,
    bool? autoCopyOnFinish,
    bool? wordByWordSrt,
    bool? includeTimestampsInTxt,
  }) {
    return AsrSettings(
      selectedModelFile: selectedModelFile ?? this.selectedModelFile,
      selectedLangCode: selectedLangCode ?? this.selectedLangCode,
      threads: threads ?? this.threads,
      beamWidth: beamWidth ?? this.beamWidth,
      enableParagraphs: enableParagraphs ?? this.enableParagraphs,
      autoCopyOnFinish: autoCopyOnFinish ?? this.autoCopyOnFinish,
      wordByWordSrt: wordByWordSrt ?? this.wordByWordSrt,
      includeTimestampsInTxt: includeTimestampsInTxt ?? this.includeTimestampsInTxt,
    );
  }

  factory AsrSettings.fromJson(Map<String, dynamic> json) {
    return AsrSettings(
      selectedModelFile: (json['selectedModelFile'] as String?) ?? 'ar.tzf',
      selectedLangCode: (json['selectedLangCode'] as String?) ?? 'ar',
      threads: ((json['threads'] as num?) ?? 2).toInt().clamp(1, 8),
      beamWidth: ((json['beamWidth'] as num?) ?? 4).toInt().clamp(1, 8),
      enableParagraphs: (json['enableParagraphs'] as bool?) ?? true,
      autoCopyOnFinish: (json['autoCopyOnFinish'] as bool?) ?? false,
      wordByWordSrt: (json['wordByWordSrt'] as bool?) ?? false,
      includeTimestampsInTxt: (json['includeTimestampsInTxt'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'selectedModelFile': selectedModelFile,
        'selectedLangCode': selectedLangCode,
        'threads': threads,
        'beamWidth': beamWidth,
        'enableParagraphs': enableParagraphs,
        'autoCopyOnFinish': autoCopyOnFinish,
        'wordByWordSrt': wordByWordSrt,
        'includeTimestampsInTxt': includeTimestampsInTxt,
      };
}
