import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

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

/// Formlar için kaydedilmemiş değişiklik koruması (TP-020F).
///
/// Teklif ve servis formundaki desenin aynısı: form "kayıtlı" durumunun
/// imzasını tutar; Geri, üst bağlantı, Ana Panel ve sistem geri çıkış anında
/// [confirmLeave] ile karar verir. Değişiklik yoksa hiçbir şey sorulmaz.
mixin UnsavedChangesGuard<T extends StatefulWidget> on State<T> {
  String? _savedSignature;
  bool _leaveApproved = false;

  /// Kullanıcının değiştirebildiği her şeyin özeti.
  String formSignature();

  /// Diyalog metni öznesi (ör. "Faturada").
  String get unsavedSubject;

  /// Düğme anahtarlarının öneki (`<prefix>_leave_stay`).
  String get unsavedKeyPrefix;

  /// Geri gidilecek yığın yoksa açılacak rota.
  String get leaveFallbackRoute;

  /// Form ilk kez dolduğunda / kaydedildiğinde çağrılır.
  void markSaved() => _savedSignature = formSignature();

  /// Başarılı kayıttan sonra: çıkışta artık sorma.
  void approveLeave() => _leaveApproved = true;

  bool get hasUnsavedChanges =>
      !_leaveApproved &&
      _savedSignature != null &&
      formSignature() != _savedSignature;

  Future<bool> confirmLeave() async {
    if (!hasUnsavedChanges) return true;
    final leave = await showUnsavedChangesDialog(
      context,
      subject: unsavedSubject,
      keyPrefix: unsavedKeyPrefix,
    );
    if (leave && mounted) {
      setState(() => _leaveApproved = true);
      return true;
    }
    return false;
  }

  /// Sistem geri tuşu için sarmalayıcı. canPop yalnız rebuild'de okunur;
  /// metin alanları rebuild tetiklemediği için karar çıkış anında verilir.
  Widget guardUnsavedChanges(Widget child) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || !await confirmLeave() || !mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.canPop() ? context.pop() : context.go(leaveFallbackRoute);
      });
    },
    child: child,
  );
}
