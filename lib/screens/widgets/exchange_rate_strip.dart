import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_theme.dart';
import '../../models/exchange_rate_snapshot.dart';

/// Formlardaki tek satırlık kur şeridi (teklif ve servis formu ortak).
///
/// Normal durumda yalnız kur, tarih, kaynak ve yenile görünür. Uyarı satırı
/// yalnız gerçekten sorun varken çıkar: TCMB hatası, önbellek kuru ya da
/// geçersiz kur.
class ExchangeRateStrip extends StatelessWidget {
  final ExchangeRateSnapshot? usd;
  final ExchangeRateSnapshot? eur;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;
  final String lockNote;

  const ExchangeRateStrip({
    super.key,
    required this.usd,
    this.eur,
    required this.loading,
    required this.error,
    required this.onRefresh,
    this.lockNote = 'Kaydedilen belgeye sabitlenir.',
  });

  static final _fmt = NumberFormat('#,##0.00', 'tr_TR');

  Widget _kv(String label, String value) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$label ',
          style: const TextStyle(color: AppTheme.textMedium),
        ),
        TextSpan(
          text: value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppTheme.textDark,
          ),
        ),
      ],
    ),
    style: const TextStyle(fontSize: 13),
  );

  /// Gösterilecek uyarı; sorun yoksa null.
  String? warning(DateFormat date) {
    if (error != null) return error;
    final rate = usd;
    if (rate == null) return null;
    if (rate.rate <= 0) {
      return 'Geçersiz kur (${_fmt.format(rate.rate)}). Kuru yenileyin.';
    }
    if (rate.stale || (eur?.stale ?? false)) {
      return 'TCMB bağlantısı kurulamadı; son önbellek kuru '
          '(${date.format(rate.rateDate)}) kullanılıyor.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('dd.MM.yyyy');
    final message = warning(date);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD8E3EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.currency_exchange_outlined,
                size: 18,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: usd == null
                    ? Text(
                        loading ? 'Kur yükleniyor…' : 'Kur alınamadı.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.textMedium,
                        ),
                      )
                    : Wrap(
                        spacing: 18,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _kv('USD/TRY', _fmt.format(usd!.rate)),
                          if (eur != null)
                            _kv('EUR/TRY', _fmt.format(eur!.rate)),
                          _kv('Kur tarihi', date.format(usd!.rateDate)),
                          _kv('Kaynak', usd!.source),
                          Text(
                            lockNote,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textLight,
                            ),
                          ),
                        ],
                      ),
              ),
              IconButton(
                tooltip: 'Kuru Yenile',
                onPressed: loading ? null : onRefresh,
                icon: loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_outlined, size: 20),
              ),
            ],
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF9A6A00),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
