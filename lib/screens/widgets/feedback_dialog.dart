import 'package:flutter/material.dart';

import '../../core/api_exception.dart';
import '../../core/build_info.dart';
import '../../services/system_service.dart';

/// Pilot "Geri Bildirim Notu" (TP-020I): tarih, sürüm, ekran ve serbest metin
/// yalnız bu bilgisayardaki `%LOCALAPPDATA%\TeklifPro\pilot_feedback.jsonl`
/// dosyasına eklenir. Hiçbir yere gönderilmez.
Future<void> showFeedbackDialog(
  BuildContext context, {
  required String screen,
  SystemService? service,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) =>
        _FeedbackDialog(screen: screen, service: service ?? SystemService()),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Not kaydedildi (yalnız bu bilgisayarda).')),
    );
  }
}

class _FeedbackDialog extends StatefulWidget {
  final String screen;
  final SystemService service;

  const _FeedbackDialog({required this.screen, required this.service});

  @override
  State<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<_FeedbackDialog> {
  final _text = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_text.text.trim().isEmpty) {
      setState(() => _error = 'Kısa bir not yazın.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.feedback(
        screen: widget.screen,
        text: _text.text.trim(),
        appVersion: BuildInfo.label,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = parseApiError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // Kısa ekran/klavye/büyük yazıda başlık+içerik kayar; eylemler sabit kalır.
      scrollable: true,
      title: const Text('Geri Bildirim Notu'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ekran: ${widget.screen} · ${BuildInfo.label}',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('feedback_text'),
              controller: _text,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                hintText: 'Nerede duraksadınız, ne beklediniz?',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Not yalnız bu bilgisayara kaydedilir, hiçbir yere gönderilmez.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          key: const ValueKey('feedback_save'),
          onPressed: _busy ? null : _save,
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
