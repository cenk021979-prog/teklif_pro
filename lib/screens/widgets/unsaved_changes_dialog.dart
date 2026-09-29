import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

/// Formdan kaydetmeden çıkarken sorulan ortak soru.
///
/// [keyPrefix] düğme anahtarlarını belirler (`<prefix>_leave_stay`,
/// `<prefix>_leave_discard`). true yalnız "Kaydetmeden Çık" seçilirse döner.
Future<bool> showUnsavedChangesDialog(
  BuildContext context, {
  required String subject,
  required String keyPrefix,
}) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Kaydedilmemiş değişiklikler'),
      content: Text(
        '$subject kaydetmediğiniz değişiklikler var. Çıkarsanız bu değişiklikler kaybolur.',
      ),
      actions: [
        TextButton(
          key: ValueKey('${keyPrefix}_leave_stay'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Formda Kal'),
        ),
        FilledButton(
          key: ValueKey('${keyPrefix}_leave_discard'),
          style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Kaydetmeden Çık'),
        ),
      ],
    ),
  );
  return leave == true;
}
