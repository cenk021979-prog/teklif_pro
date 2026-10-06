import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/workspace.dart';
import '../../models/customer.dart';
import '../../models/visit.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../providers/visit_provider.dart';
import '../../services/service_chain_service.dart';
import '../../services/service_photo_service.dart';
import '../../services/user_admin_service.dart';
import '../../services/visit_document_service.dart';
import '../widgets/action_menu_row.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';
import 'visit_ui_actions.dart';
import 'widgets/service_chain_widgets.dart';
import 'widgets/service_photo_gallery.dart';

class VisitDetailScreen extends StatefulWidget {
  final int visitId;

  /// Testlerde sahte fotoğraf servisi verilir.
  final ServicePhotoService? photoService;
  final ServiceChainService? chainService;
  final UserAdminService? userService;

  const VisitDetailScreen({
    super.key,
    required this.visitId,
    this.photoService,
    this.chainService,
    this.userService,
  });

  @override
  State<VisitDetailScreen> createState() => _VisitDetailScreenState();
}

class _VisitDetailScreenState extends State<VisitDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final visitProvider = context.read<VisitProvider>();
      final customerProvider = context.read<CustomerProvider>();
      if (visitProvider.items.isEmpty) {
        await visitProvider.load();
      }
      if (!mounted) return;
      if (customerProvider.items.isEmpty) {
        await customerProvider.load();
      }
    });
  }

  ServiceVisit? _visit(VisitProvider provider) =>
      provider.items.where((item) => item.id == widget.visitId).firstOrNull;

  Customer? _customer(List<Customer> customers, int id) =>
      customers.where((item) => item.id == id).firstOrNull;

  String _customerName(List<Customer> customers, int id) =>
      _customer(customers, id)?.companyName ?? 'Müşteri #$id';

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      context.pop();
    } else {
      context.go('/visits');
    }
  }

  Future<void> _handleMenuAction(
    String value,
    ServiceVisit visit, {
    Customer? customer,
  }) async {
    if (value == 'print') {
      await VisitUiActions.previewVisit(
        context,
        visit: visit,
        customer: customer,
      );
      return;
    }

    if (value == 'mail') {
      await VisitUiActions.showSendEmailDialog(
        context,
        visit: visit,
        customer: customer,
      );
      return;
    }

    if (value == 'edit') {
      context.push('/visits/${visit.id}/edit');
      return;
    }

    if (value == 'delete') {
      final confirmed = await showDestructiveConfirmDialog(
        context,
        title: 'Servis Formunu Sil',
        message:
            '${visit.serviceCode ?? 'Bu'} servis formunu silmek istediğinizden emin misiniz?',
      );
      if (!confirmed || !mounted) {
        return;
      }
      await context.read<VisitProvider>().delete(visit.id);
      if (mounted) {
        _goBack();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visitProvider = context.watch<VisitProvider>();
    final customerProvider = context.watch<CustomerProvider>();
    final visit = _visit(visitProvider);
    final customer = visit == null
        ? null
        : _customer(customerProvider.items, visit.customerId);

    if (visitProvider.loading && visit == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (visit == null) {
      return Scaffold(
        appBar: const AppOperationAppBar(
          title: 'Servis Formu Bulunamadı',
          parentTitle: 'Servisler',
          parentRoute: '/visits',
        ),
        body: const Center(
          child: Text(
            'Servis formu bulunamadı',
            style: TextStyle(color: AppTheme.textMedium),
          ),
        ),
      );
    }

    final pricing = visit.customerPricing;
    // Muhasebe formu görür ve çıktı alır; gönderme/düzenleme/silme Servis'te.
    final user = context.watch<AuthProvider>().user;
    final canWrite = Workspace.canOpen(user, '/visits/new');

    return Scaffold(
      appBar: AppOperationAppBar(
        title: visit.serviceCode ?? 'Servis Formu',
        parentTitle: 'Servisler',
        parentRoute: '/visits',
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: 'Servis formu işlemleri',
            onSelected: (value) =>
                _handleMenuAction(value, visit, customer: customer),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'print',
                child: ActionMenuRow(
                  icon: Icons.print_outlined,
                  label: 'Servis Çıktısı',
                ),
              ),
              if (canWrite) ...const [
                PopupMenuItem(
                  value: 'mail',
                  child: ActionMenuRow(
                    icon: Icons.email_outlined,
                    label: 'Mail Gönder',
                  ),
                ),
                PopupMenuItem(
                  value: 'edit',
                  child: ActionMenuRow(
                    icon: Icons.edit_outlined,
                    label: 'Düzenle',
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ActionMenuRow(
                    icon: Icons.delete_outline,
                    label: 'Sil',
                    color: Color(0xFFEF4444),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
      body: AppScrollableBody(
        maxWidth: 1080,
        children: [
          AppPageIntro(
            badge: visit.statusLabel,
            icon: Icons.build_circle_outlined,
            title: _customerName(customerProvider.items, visit.customerId),
            subtitle:
                '${visit.serviceCode ?? 'Servis belgesi'} için müşteri servis ve tutar özeti',
            supporting: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppIntroSectionLabel(
                  label: 'Servis Özeti',
                  icon: Icons.insights_outlined,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    AppIntroStatCard(
                      label: 'Servis Bedeli',
                      value: visit.formattedPayableTotalTl,
                    ),
                    AppIntroStatCard(
                      label: 'Ücret Durumu',
                      value: visit.chargeTypeLabel,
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
                    if (canWrite)
                      AppIntroActionButton(
                        icon: Icons.edit_outlined,
                        label: 'Düzenle',
                        onPressed: () => _handleMenuAction(
                          'edit',
                          visit,
                          customer: customer,
                        ),
                      ),
                    AppIntroActionButton(
                      icon: Icons.print_outlined,
                      label: 'Yazdır',
                      onPressed: () =>
                          _handleMenuAction('print', visit, customer: customer),
                      emphasized: true,
                    ),
                    if (canWrite) ...[
                      AppIntroActionButton(
                        icon: Icons.email_outlined,
                        label: 'Mail',
                        onPressed: () => _handleMenuAction(
                          'mail',
                          visit,
                          customer: customer,
                        ),
                      ),
                      AppIntroActionButton(
                        icon: Icons.delete_outline,
                        label: 'Sil',
                        onPressed: () => _handleMenuAction(
                          'delete',
                          visit,
                          customer: customer,
                        ),
                        destructive: true,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          AppSectionCard(
            icon: Icons.event_note_outlined,
            title: 'Ziyaret Bilgileri',
            children: [
              AdaptiveFieldRow(
                maxColumns: 3,
                minItemWidth: 220,
                children: [
                  _InfoPanel(
                    label: 'Planlanan Tarih',
                    value: DateFormat(
                      'dd.MM.yyyy HH:mm',
                      'tr_TR',
                    ).format(visit.scheduledDate),
                  ),
                  _InfoPanel(
                    label: 'Gerçekleşen Tarih',
                    value: visit.actualDate == null
                        ? '-'
                        : DateFormat(
                            'dd.MM.yyyy HH:mm',
                            'tr_TR',
                          ).format(visit.actualDate!),
                  ),
                  _InfoPanel(label: 'Durum', value: visit.statusLabel),
                  _InfoPanel(
                    label: 'Ücret Durumu',
                    value: visit.chargeTypeLabel,
                  ),
                  _InfoPanel(
                    label: 'Teknik Personel',
                    value: visit.technicianName ?? '-',
                  ),
                ],
              ),
              _DetailLine('Şikayet / Talep', visit.complaint),
              _DetailLine('Yapılan İşlem', visit.technicianNotes),
            ],
          ),
          const SizedBox(height: 20),
          VisitResultCard(
            visit: visit,
            canWrite: canWrite,
            canReadRequests: Workspace.canOpen(user, '/service-requests'),
            currentUserId: user?.id,
            chain: widget.chainService ?? ServiceChainService(),
            users: widget.userService ?? UserAdminService(),
          ),
          const SizedBox(height: 20),
          AppSectionCard(
            icon: Icons.inventory_2_outlined,
            title: 'Malzeme ve Hizmet',
            children: [
              for (final item in pricing.items)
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
                        item.materialName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textDark,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _MiniPill('Miktar ${item.formattedQuantity}'),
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (pricing.hasDiscount)
                      Text(
                        [
                          if (pricing.materialDiscountTl > 0)
                            'Malzeme indirimi -${formatCustomerTl(pricing.materialDiscountTl)}',
                          if (pricing.laborDiscountTl > 0)
                            'Servis indirimi -${formatCustomerTl(pricing.laborDiscountTl)}',
                        ].join(' · '),
                        key: const ValueKey('visit_detail_discounts'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textMedium,
                        ),
                      ),
                    // İç bilgi: hesaplanan tutar. Müşteri belgesinde yok.
                    Text(
                      visit.isChargeable
                          ? 'Hesaplanan ${pricing.formattedSubtotalTl} · '
                                'final 50 TL\'ye yuvarlanır'
                          : '${visit.chargeTypeLabel} · ücretlendirilmez',
                      key: const ValueKey('visit_detail_internal'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMedium,
                      ),
                    ),
                    const Divider(height: 20),
                    _SummaryRow(
                      VisitDocumentService.totalLabel,
                      visit.formattedPayableTotalTl,
                      highlighted: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if ((visit.notes ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            AppSectionCard(
              icon: Icons.notes_outlined,
              title: 'Notlar',
              children: [_DetailLine('Müşteri Notu', visit.notes)],
            ),
          ],
          // Fotoğraf yalnız sade (v2) servis formunda eklenir.
          if (visit.isV2)
            ServicePhotoGallery(
              visitId: visit.id,
              service: widget.photoService,
            ),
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

class _DetailLine extends StatelessWidget {
  final String label;
  final String? value;

  const _DetailLine(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final text = (value ?? '').trim();
    if (text.isEmpty) {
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
            text,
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
