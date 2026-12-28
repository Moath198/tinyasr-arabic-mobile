import 'package:flutter/material.dart';

import '../models/asr_models.dart';
import '../services/export_service.dart';

class TranscriptDetailScreen extends StatefulWidget {
  final TranscriptRecord record;
  final bool wordByWordSrt;
  final bool includeTimestampsInTxt;
  final VoidCallback onDelete;

  const TranscriptDetailScreen({
    super.key,
    required this.record,
    required this.wordByWordSrt,
    required this.includeTimestampsInTxt,
    required this.onDelete,
  });

  @override
  State<TranscriptDetailScreen> createState() => _TranscriptDetailScreenState();
}

class _TranscriptDetailScreenState extends State<TranscriptDetailScreen> {
  bool _showWordTimestamps = false;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rec = widget.record;
    final langLabel = findLanguageLabelAr(rec.languageCode);
    final text = rec.fullText.isNotEmpty ? rec.fullText : joinTranscriptWords(rec.words);

    final timedWords = rec.words
        .where((w) => w.text.trim().isNotEmpty && w.text != '\n' && w.text != '\n\n')
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          rec.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'حذف',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () {
              widget.onDelete();
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoChip(
                icon: rec.sourceType == TranscriptSourceType.videoFile
                    ? Icons.videocam_outlined
                    : rec.sourceType == TranscriptSourceType.audioFile
                        ? Icons.audio_file_outlined
                        : Icons.mic_none_rounded,
                label: rec.sourceType == TranscriptSourceType.videoFile
                    ? 'فيديو'
                    : rec.sourceType == TranscriptSourceType.audioFile
                        ? 'ملف صوتي'
                        : 'تسجيل مباشر',
              ),
              _InfoChip(icon: Icons.translate_rounded, label: langLabel),
              _InfoChip(
                icon: Icons.schedule_rounded,
                label: ExportService.formatClock(rec.durationSeconds),
              ),
              _InfoChip(
                icon: Icons.notes_rounded,
                label: '${rec.wordCount} كلمة',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: text.isEmpty
                      ? null
                      : () async {
                          await ExportService.copyText(text);
                          _toast('تم نسخ النص إلى الحافظة');
                        },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('نسخ النص'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: text.isEmpty
                    ? null
                    : () => ExportService.shareTxt(
                          title: rec.title,
                          words: rec.words,
                          fallbackText: text,
                          includeTimestamps: widget.includeTimestampsInTxt,
                        ),
                icon: const Icon(Icons.description_outlined, size: 18),
                label: const Text('TXT'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: timedWords.isEmpty
                    ? null
                    : () => ExportService.shareSrt(
                          title: rec.title,
                          words: rec.words,
                          wordByWord: widget.wordByWordSrt,
                        ),
                icon: const Icon(Icons.subtitles_outlined, size: 18),
                label: const Text('SRT'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment<bool>(
                value: false,
                icon: Icon(Icons.article_outlined),
                label: Text('النص الكامل'),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: Icon(Icons.timer_outlined),
                label: Text('توقيت الكلمات'),
              ),
            ],
            selected: {_showWordTimestamps},
            onSelectionChanged: (s) => setState(() => _showWordTimestamps = s.first),
          ),
          const SizedBox(height: 14),
          if (!_showWordTimestamps)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: SelectableText(
                text.isEmpty ? 'لا يوجد نص.' : text,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      height: 1.85,
                      fontSize: 17,
                    ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: timedWords.isEmpty
                  ? const Text('لا تتوفر طوابع زمنية لهذا السجل.')
                  : Wrap(
                      spacing: 6,
                      runSpacing: 8,
                      children: timedWords.map((w) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                w.text,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                ExportService.formatClock(w.start),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.primary,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
            ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: scheme.primary),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 12.5)),
        ],
      ),
    );
  }
}
