# صوت إلى نص — TinyASR Mobile (Flutter)

تطبيق موبايل (Android / iOS) لتحويل الصوت إلى نص **بالكامل محلياً على الجهاز (Offline)** باستخدام مكتبة ونماذج **[tinyasr](https://github.com/dkaraush/tinyasr)** الأصلية (INT4 بحجم ~30–38 ميجابايت لكل حزمة لغة).

## المميزات الأساسية
- **العربية الفصحى + 11 لهجة عربية** في حزمة واحدة (~31.3 ميجا): الفصحى، المصرية، الشامية، الخليجية، العراقية، المغربية، الجزائرية، التونسية، الليبية، السودانية، اليمنية، الموريتانية (بالإضافة لدعم 75 لغة أخرى قابلة للتحميل حسب الحاجة).
- **تسجيل مباشر من الميكروفون (Streaming)** مع كتابة فورية أثناء الكلام، ثم تحسين تلقائي للنص وتقسيم فقرات عبر `tinypar` عند الإيقاف.
- **تفريغ ملفات الصوت والفيديو في الخلفية بدون تشغيل السماعات الخارجية**:
  - **Android**: يفك ترميز المسار الصوتي عبر `MediaExtractor` + `MediaCodec` مباشرة إلى PCM 16 kHz Float32 أحادي القناة بدون أي `AudioTrack` أو `MediaPlayer` + خدمة خلفية صامتة (`TranscriptionForegroundService`) لإظهار التقدم.
  - **iOS**: يفك ترميز المسار الصوتي عبر `AVAssetReader` مباشرة إلى PCM 16 kHz Float32 بدون تشغيل أي صوت.
- **تصدير ومشاركة**: نسخ سريع للحافظة، تصدير **TXT** (مع أو بدون توقيت)، تصدير **SRT** ذكي (أو كلمة بكلمة مع توقيت كل كلمة).
- **سجل محلي قابل للبحث** لحفظ جميع التفريغات والرجوع إليها ومراجعتها مع طوابع زمنية لكل كلمة.
- **خصوصية تامة**: لا يُرسل أي صوت لأي خادم خارجي.

## البنية التقنية
- `third_party/` — كود مكتبة `dkaraush/tinyasr` مع `crate-type = ["rlib", "staticlib", "cdylib"]`.
- `android/app/src/main/jniLibs/{arm64-v8a,armeabi-v7a,x86_64}/libtinyasr.so` — المكتبة الأصلية المترجمة بـ Rust + NDK 28.2 (محاذية لصفحات 16KB).
- `android/app/src/main/kotlin/com/tinyasr/app/tinyasr_mobile/SilentAudioExtractor.kt` — مستخرج صوت الفيديو الصامت.
- `android/app/src/main/kotlin/com/tinyasr/app/tinyasr_mobile/TranscriptionForegroundService.kt` — خدمة خلفية صامتة.
- `ios/Runner/SilentAudioExtractor.swift` — مستخرج صوت الفيديو الصامت لـ iOS.
- `lib/services/tinyasr_bindings.dart` — ربط `dart:ffi` الكامل مع `tinyasr.h` و `tinylid.h`.
- `lib/services/tinyasr_engine.dart` — Isolate خلفي لمعالجة الصوت دون تجميد الواجهة.
- `lib/services/model_manager.dart` — تحميل النماذج من GitHub مع بديل احتياطي من HuggingFace وفك ضغط gzip مباشر على الجهاز.

## إعادة بناء المكتبة الأصلية
### Android
```bash
./scripts/build_native.sh
flutter build apk --release
```

### iOS (على macOS مع Xcode)
```bash
./scripts/build_ios.sh
# ثم أضف ios/Frameworks/tinyasr.xcframework إلى Runner target في Xcode
flutter build ios --release
```

## الترخيص
يتضمن هذا المشروع مكتبة ونماذج **[tinyasr](https://github.com/dkaraush/tinyasr)** المرخصة بموجب **GPL-3.0-or-later**، وكاشف الصوت **Silero VAD** المرخص بموجب **MIT**. راجع ملف `third_party/LICENSE` للتفاصيل.
