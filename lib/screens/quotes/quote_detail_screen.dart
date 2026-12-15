import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/quantity_format.dart';
import '../../core/browser_file_download.dart';
import '../../core/desktop_file_saver.dart';
import '../../models/customer.dart';
import '../../models/quote.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/invoice_provider.dart';
import '../../providers/quote_provider.dart';
import '../../services/quote_document_service.dart';
import '../../services/quote_excel_service.dart';
import '../widgets/action_menu_row.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';
import 'quote_ui_actions.dart';

class QuoteDetailScreen extends StatefulWidget {
  final int quoteId;
  final Object? warningVisit;

  const QuoteDetailScreen({super.key, required this.quoteId, this.warningVisit});

  @override
  State<QuoteDetailScreen> createState() => _QuoteDetailScreenState();
}

class _QuoteDetailScreenState extends State<QuoteDetailScreen> {
  final _currency = NumberFormat('#,##0.00', 'tr_TR');
  final _date = DateFormat('dd.MM.yyyy', 'tr_TR');
  List<String> _pricingWarnings = const [];

  @override
  void initState() {
    super.initState();
    _startVisit();
  }

  @override
  void didUpdateWidget(QuoteDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.quoteId != widget.quoteId ||
        oldWidget.warningVisit != widget.warningVisit) {
      _startVisit();
    }
  }

  void _startVisit() {
    final id = widget.quoteId;
    _pricingWarnings = context.read<QuoteProvider>().takePricingWarnings(
      id,
      widget.warningVisit,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.quoteId != id) return;
      final quoteProvider = context.read<QuoteProvider>();
      final customerProvider = context.read<CustomerProvider>();
      if (quoteProvider.items.isEmpty) {
        await quoteProvider.load();
      }
      if (!mounted || widget.quoteId != id) return;
      await quoteProvider.loadRevisions(id);
      if (!mounted || widget.quoteId != id) return;
      if (customerProvider.items.isEmpty) {
        await customerProvider.load();
      }
    });
  }

  Quote? _quote(QuoteProvider provider) =>
      provider.items.where((item) => item.id == widget.quoteId).firstOrNull;

  Customer? _customer(List<Customer> customers, int id) =>
      customers.where((item) => item.id == id).firstOrNull;

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      context.pop();
    } else {
      context.go('/quotes');
    }
  }

  Future<void> _handleMenuAction(
    String value, {
    required Quote quote,
    required Customer? customer,
  }) async {
    final quotes = context.read<QuoteProvider>();
    final invoices = context.read<InvoiceProvider>();

    if (value == 'print') {
      await QuoteUiActions.printQuote(
        context,
        quote: quote,
        customer: customer,
      );
    } else if (value == 'excel') {
      await _exportExcel(quote, customer);
    } else if (value.startsWith('status:')) {
      await _changeStatus(quote, value.substring('status:'.length));
    } else if (value == 'edit' || value == 'revision') {
      context.push('/quotes/${quote.id}/edit');
    } else if (value == 'invoice') {
      await invoices.createFromQuote(quote.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Fatura oluşturuldu')));
      }
    } else if (value == 'delete') {
      final confirmed = await showDestructiveConfirmDialog(
        context,
        title: 'Teklifi Sil',
        message:
            '${quote.title} teklif kaydını silmek istediğinizden emin misiniz?',
      );
      if (!confirmed || !mounted) {
        return;
      }
      await quotes.delete(quote.id);
      if (mounted) {
        _goBack();
      }
    }
  }

  /// Arayüzde sunulan geçişler (backend kuralının alt kümesi).
  static const _nextStatuses = <String, List<String>>{
    'draft': ['sent'],
    'sent': ['accepted', 'rejected', 'expired'],
  };

  static const _statusActions = <String, (String, IconData)>{
    'sent': ('Gönderildi', Icons.send_outlined),
    'accepted': ('Kabul Edildi', Icons.check_circle_outline),
    'rejected': ('Reddedildi', Icons.cancel_outlined),
    'expired': ('Süresi Doldu', Icons.event_busy_outlined),
  };

  static const _statusConfirm = <String, String>{
    'accepted':
        'Teklif kabul edildi olarak işaretlenecek. Kabul edilen teklif artık değiştirilemez ve yeni revizyon açılamaz.',
    'rejected': 'Teklif reddedildi olarak işaretlenecek.',
    'expired': 'Teklifin süresi doldu olarak işaretlenecek.',
  };

  Future<void> _changeStatus(Quote quote, String status) async {
    final label = _statusActions[status]?.$1 ?? status;
    final message = _statusConfirm[status];
    if (message != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Durum: $label'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              key: const ValueKey('quote_status_confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Onayla'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    try {
      await context.read<QuoteProvider>().updateStatus(quote.id, status);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Teklif durumu: $label')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        buildErrorSnackBar(
          'Durum güncellenemedi. Sayfayı yenileyip tekrar deneyin.',
        ),
      );
    }
  }

  Future<void> _exportExcel(Quote quote, Customer? customer) async {
    final auth = context.read<AuthProvider>();
    try {
      final bytes = QuoteExcelService.buildQuoteXlsx(
        quote: quote,
        customer: customer,
        user: auth.user,
      );
      final filename = QuoteExcelService.safeFileName(quote, customer);

      if (kIsWeb) {
        final downloaded = await downloadFile(
          bytes,
          filename,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                downloaded
                    ? 'Excel teklif dosyası indirildi: $filename'
                    : 'Excel dosyası indirilemedi',
              ),
            ),
          );
        }
      } else {
        final savedPath = await DesktopFileSaver.saveFileToDownloads(
          bytes,
          filename,
        );
        if (mounted) {
          if (savedPath != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Excel dosyası kaydedildi: $savedPath'),
                action: SnackBarAction(
                  label: 'Aç',
                  onPressed: () => DesktopFileSaver.openFile(savedPath),
                ),
                duration: const Duration(seconds: 6),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Excel dosyası kaydedilemedi')),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Excel oluşturulamadı: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final quoteProvider = context.watch<QuoteProvider>();
    final customerProvider = context.watch<CustomerProvider>();
    final quote = _quote(quoteProvider);
    final customer = quote == null
        ? null
        : _customer(customerProvider.items, quote.customerId);

    if (quoteProvider.loading && quote == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (quote == null) {
      return Scaffold(
        appBar: const AppOperationAppBar(
          title: 'Teklif Bulunamadı',
          parentTitle: 'Teklifler',
          parentRoute: '/quotes',
        ),
        body: const Center(
          child: Text(
            'Teklif kaydı bulunamadı',
            style: TextStyle(color: AppTheme.textMedium),
          ),
        ),
      );
    }

    final statusColor = AppTheme.statusColor(quote.status);
    final revisionChain = quoteProvider.revisionChainFor(quote);
    final isHistorical = quoteProvider.isHistoricalRevision(quote);
    final nextRevNo = quoteProvider.nextRevisionNumberFor(quote);

    return Scaffold(
      appBar: AppOperationAppBar(
        title: quote.title,
        parentTitle: 'Teklifler',
        parentRoute: '/quotes',
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: 'Teklif işlemleri',
            onSelected: (value) =>
                _handleMenuAction(value, quote: quote, customer: customer),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'print',
                child: ActionMenuRow(
                  icon: Icons.print_outlined,
                  label: 'Teklif Çıktısı',
                ),
              ),
              const PopupMenuItem(
                value: 'excel',
                child: ActionMenuRow(
                  icon: Icons.table_chart_outlined,
                  label: 'Excel Çıktısı',
                ),
              ),
              if (!isHistorical)
                for (final next in _nextStatuses[quote.status] ?? const [])
                  PopupMenuItem(
                    value: 'status:$next',
                    child: ActionMenuRow(
                      icon: _statusActions[next]!.$2,
                      label: _statusActions[next]!.$1,
                    ),
                  ),
              if (quote.status == 'draft')
                const PopupMenuItem(
                  value: 'edit',
                  child: ActionMenuRow(
                    icon: Icons.edit_outlined,
                    label: 'Düzenle',
                  ),
                ),
              if (quote.status != 'draft' && quote.status != 'accepted')
                const PopupMenuItem(
                  value: 'revision',
                  child: ActionMenuRow(
                    icon: Icons.history_edu_outlined,
                    label: 'Yeni Revizyon Aç',
                  ),
                ),
              if (quote.status == 'accepted')
                const PopupMenuItem(
                  value: 'invoice',
                  child: ActionMenuRow(
                    icon: Icons.receipt_long_outlined,
                    label: 'Fatura Oluştur',
                  ),
                ),
              const PopupMenuItem(
                value: 'delete',
                child: ActionMenuRow(
                  icon: Icons.delete_outline,
                  label: 'Sil',
                  color: Color(0xFFEF4444),
                ),
              ),
            ],
          ),
        ],
      ),
      body: AppScrollableBody(
        maxWidth: 1080,
        children: [
          if (_pricingWarnings.isNotEmpty) ...[
            AppSectionCard(
              title: 'Teklif kaydedildi · Fiyat uyarısı',
              icon: Icons.warning_amber_rounded,
              children: [for (final warning in _pricingWarnings) Text(warning)],
            ),
            const SizedBox(height: 16),
          ],
          AppPageIntro(
            badge: '${quote.quoteCode ?? 'Teklif'} • ${quote.revisionLabel}',
            icon: Icons.request_quote_outlined,
            title: quote.title,
            subtitle:
                '${quote.customerCompanyName ?? customer?.companyName ?? 'Firma seçilmedi'} için hazırlanan teklif belgesi.',
            supporting: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppIntroSectionLabel(
                  label: 'Belge Özeti',
                  icon: Icons.insights_outlined,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    AppIntroStatCard(
                      label: 'Revizyon',
                      value: isHistorical
                          ? '${quote.revisionLabel} (Geçmiş)'
                          : '${quote.revisionLabel} (Güncel)',
                      accentColor: isHistorical
                          ? const Color(0xFFD97706)
                          : AppTheme.primary,
                    ),
                    AppIntroStatCard(
                      label: 'Durum',
                      value: quote.statusLabel,
                      accentColor: statusColor,
                    ),
                    AppIntroStatCard(
                      label: quote.vatIncluded
                          ? 'Toplam TL (KDV dahil)'
                          : 'Toplam TL (KDV hariç)',
                      value: '${_currency.format(quote.customerTotal)} ₺',
                    ),
                    AppIntroStatCard(
                      label: 'USD karşılığı',
                      value: '${_currency.format(quote.customerTotalUsd)} USD',
                    ),
                  ],
                ),
              ],
            ),
            trailing: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppIntroSectionLabel(
                  label: 'Hızlı İşlemler',
                  icon: Icons.bolt_outlined,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    AppIntroActionButton(
                      icon: Icons.print_outlined,
                      label: 'Çıktı',
                      onPressed: () => _handleMenuAction(
                        'print',
                        quote: quote,
                        customer: customer,
                      ),
                      emphasized: true,
                    ),
                    if (!isHistorical)
                      for (final next
                          in _nextStatuses[quote.status] ?? const [])
                        AppIntroActionButton(
                          key: ValueKey('quote_status_$next'),
                          icon: _statusActions[next]!.$2,
                          label: _statusActions[next]!.$1,
                          onPressed: () => _handleMenuAction(
                            'status:$next',
                            quote: quote,
                            customer: customer,
                          ),
                        ),
                    if (quote.status == 'draft')
                      AppIntroActionButton(
                        icon: Icons.edit_outlined,
                        label: 'Düzenle',
                        onPressed: () => _handleMenuAction(
                          'edit',
                          quote: quote,
                          customer: customer,
                        ),
                      )
                    else if (quote.status != 'accepted')
                      AppIntroActionButton(
                        icon: Icons.history_edu_outlined,
                        label: 'Yeni Revizyon',
                        onPressed: () => _handleMenuAction(
                          'revision',
                          quote: quote,
                          customer: customer,
                        ),
                      ),
                    if (quote.status == 'accepted')
                      AppIntroActionButton(
                        icon: Icons.receipt_long_outlined,
                        label: 'Fatura',
                        onPressed: () => _handleMenuAction(
                          'invoice',
                          quote: quote,
                          customer: customer,
                        ),
                      ),
                    AppIntroActionButton(
                      icon: Icons.delete_outline,
                      label: 'Sil',
                      onPressed: () => _handleMenuAction(
                        'delete',
                        quote: quote,
                        customer: customer,
                      ),
                      destructive: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isHistorical) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_edu_outlined,
                    color: Color(0xFFD97706),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Geçmiş Revizyon (${quote.revisionLabel}) görüntüleniyor. Bu kayıt donmuş ticari snapshot olarak korunmaktadır; düzenleyip değişiklik kaydettiğinizde mevcut kayıt değişmez, R$nextRevNo oluşturulur.',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          AppSectionCard(
            icon: Icons.business_outlined,
            title: 'Firma Bilgileri',
            children: [
              _InfoLine(
                'Firma',
                quote.customerCompanyName ?? customer?.companyName,
              ),
              _InfoLine(
                'Yetkili',
                quote.customerContactName ?? customer?.contactName,
              ),
              _InfoLine('Telefon', quote.customerPhone ?? customer?.phone),
              _InfoLine('Adres', quote.customerAddress ?? customer?.address),
            ],
          ),
          const SizedBox(height: 20),
          AppSectionCard(
            icon: Icons.description_outlined,
            title: 'Belge Özeti',
            children: [
              AdaptiveFieldRow(
                maxColumns: 3,
                minItemWidth: 220,
                children: [
                  _InfoPanel(
                    label: 'Teklif Tarihi',
                    value: _date.format(quote.issuedAt ?? quote.createdAt),
                  ),
                  _InfoPanel(
                    label: 'Geçerlilik',
                    value: quote.validUntil == null
                        ? '-'
                        : _date.format(quote.validUntil!),
                  ),
                  _InfoPanel(label: 'Durum', value: quote.statusLabel),
                  _InfoPanel(
                    label: 'Teslimat',
                    value: quote.deliveryTime ?? '-',
                  ),
                  _InfoPanel(label: 'Ödeme', value: quote.paymentTerms ?? '-'),
                  _InfoPanel(
                    label: 'KDV',
                    value: quote.vatIncluded
                        ? 'Açık (toplama dahil)'
                        : 'Kapalı (KDV hariç)',
                  ),
                  _InfoPanel(
                    label: 'TCMB USD/TRY',
                    value: quote.hasExchangeRate
                        ? _currency.format(quote.exchangeRate!)
                        : '-',
                  ),
                  if (quote.eurExchangeRate != null)
                    _InfoPanel(
                      label: 'EUR/TRY',
                      value:
                          '${_currency.format(quote.eurExchangeRate!)} • ${quote.eurExchangeRateDate == null ? '-' : _date.format(quote.eurExchangeRateDate!)} • ${quote.eurExchangeRateSource ?? '-'}',
                    ),
                  _InfoPanel(
                    label: 'Kur Tarihi',
                    value: quote.exchangeRateDate == null
                        ? '-'
                        : _date.format(quote.exchangeRateDate!),
                  ),
                  _InfoPanel(
                    label: 'Kur Kaynağı',
                    value: quote.exchangeRateSource ?? '-',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          AppSectionCard(
            icon: Icons.view_list_outlined,
            title: 'Teklif Kalemleri',
            children: [
              for (final item in quote.items)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FBFD),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFD8E3EE)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        QuoteDocumentService.formatDescription(
                          item.description,
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textDark,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _MiniPill(
                            'Kod ${QuoteDocumentService.formatProductCode(item.productCode, item.description)}',
                          ),
                          _MiniPill(
                            'Miktar ${formatQuantity(item.quantity, unit: item.unit)}',
                          ),
                          _MiniPill(
                            'Birim ${_currency.format(item.nativeUnitPrice)} ${item.priceCurrency}',
                          ),
                          if (QuoteDocumentService.shouldShowVat(quote))
                            _MiniPill('KDV %${item.vatRate}'),
                          _MiniPill(
                            'Tutar ${_currency.format(item.nativeNetLineTotal)} ${item.priceCurrency}',
                          ),
                          _MiniPill(
                            'TL Karşılık ${_currency.format(item.netLineTotal)} ₺',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF5FB),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    for (final entry in QuoteDocumentService.summaryEntries(
                      quote,
                      showVat: quote.vatIncluded,
                    )) ...[
                      if (entry.highlighted) const Divider(height: 24),
                      _SummaryRow(
                        entry.label,
                        '${_currency.format(entry.value)} ${entry.currency == 'TRY' ? '₺' : entry.currency}',
                        highlighted: entry.highlighted,
                      ),
                      if (!entry.highlighted) const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if ((quote.description ?? '').isNotEmpty ||
              (quote.notes ?? '').isNotEmpty ||
              (quote.termsAndConditions ?? '').isNotEmpty) ...[
            const SizedBox(height: 20),
            AppSectionCard(
              icon: Icons.sticky_note_2_outlined,
              title: 'Açıklamalar',
              children: [
                _InfoLine('Teklif Açıklaması', quote.description),
                _InfoLine('Koşullar', quote.termsAndConditions),
                _InfoLine('Notlar', quote.notes),
              ],
            ),
          ],
          // TP-019F: geçmiş revizyonlar ikincil bilgi; sayfanın sonunda.
          if (revisionChain.length > 1) ...[
            const SizedBox(height: 20),
            AppSectionCard(
              icon: Icons.history_rounded,
              title: 'Revizyon Geçmişi (${revisionChain.length})',
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final rev in revisionChain)
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: rev.id == quote.id
                            ? null
                            : () => context.go('/quotes/${rev.id}'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: rev.id == quote.id
                                ? AppTheme.primary.withValues(alpha: 0.1)
                                : const Color(0xFFF8FBFD),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: rev.id == quote.id
                                  ? AppTheme.primary
                                  : const Color(0xFFD8E3EE),
                              width: rev.id == quote.id ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${rev.revisionLabel} • ${rev.quoteCode ?? ''}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: rev.id == quote.id
                                      ? AppTheme.primary
                                      : AppTheme.textDark,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${_currency.format(rev.customerTotal)} ₺',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textMedium,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  final String label;
  final String value;

  const _InfoPanel({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD8E3EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textMedium,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              color: AppTheme.textDark,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final String label;
  final String? value;

  const _InfoLine(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final visibleValue = (value ?? '').trim();
    if (visibleValue.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD8E3EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textMedium,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            visibleValue,
            style: const TextStyle(
              fontSize: 14,
              color: AppTheme.textDark,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  final String text;

  const _MiniPill(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          color: AppTheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlighted;

  const _SummaryRow(this.label, this.value, {this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
              color: highlighted
                  ? const Color(0xFF17304C)
                  : const Color(0xFF5A6B7F),
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: highlighted ? 18 : 14,
            fontWeight: highlighted ? FontWeight.w800 : FontWeight.w700,
            color: highlighted
                ? const Color(0xFF1F5EA8)
                : const Color(0xFF17304C),
          ),
        ),
      ],
    );
  }
}
