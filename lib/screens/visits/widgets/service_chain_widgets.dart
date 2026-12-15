import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/api_exception.dart';
import '../../../core/app_theme.dart';
import '../../../models/service_request.dart';
import '../../../models/visit.dart';
import '../../../services/service_chain_service.dart';
import '../../../services/user_admin_service.dart';
import '../../widgets/app_shell.dart';

/// Karar kaydı 2026-10-06: servis zinciri. Her servis kapanır; parça veya
/// tekrar ziyaret gerekiyorsa eski servise bağlı yeni talep açılır.

final _dayFormat = DateFormat('dd.MM.yyyy', 'tr_TR');
final _dayTimeFormat = DateFormat('dd.MM.yyyy HH:mm', 'tr_TR');

class FollowUpDraft {
  final String reason;
  final String neededParts;
  final int? assignedUserId;
  final DateTime? scheduledDate;

  const FollowUpDraft({
    required this.reason,
    required this.neededParts,
    this.assignedUserId,
    this.scheduledDate,
  });
}

/// "Bu servisten yeni takip talebi oluştur": neden, gereken parça, atanacak
/// teknisyen, planlanan tarih.
Future<FollowUpDraft?> showFollowUpDialog(
  BuildContext context, {
  required UserAdminService users,
  int? defaultAssignee,
}) => showDialog<FollowUpDraft>(
  context: context,
  builder: (_) =>
      _FollowUpDialog(users: users, defaultAssignee: defaultAssignee),
);

class _FollowUpDialog extends StatefulWidget {
  final UserAdminService users;
  final int? defaultAssignee;

  const _FollowUpDialog({required this.users, this.defaultAssignee});

  @override
  State<_FollowUpDialog> createState() => _FollowUpDialogState();
}

class _FollowUpDialogState extends State<_FollowUpDialog> {
  final _reasonCtrl = TextEditingController();
  final _partsCtrl = TextEditingController();
  List<Technician> _technicians = const [];
  bool _failed = false;
  int? _assignee;
  DateTime? _date;

  @override
  void initState() {
    super.initState();
    widget.users
        .technicians()
        .then((list) {
          if (!mounted) return;
          setState(() {
            _technicians = list;
            if (list.any((t) => t.id == widget.defaultAssignee)) {
              _assignee = widget.defaultAssignee;
            }
          });
        })
        .catchError((Object _) {
          if (mounted) setState(() => _failed = true);
        });
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _partsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(
        () => _date = DateTime(picked.year, picked.month, picked.day, 9),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Yeni takip talebi'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('follow_up_dialog_reason'),
              controller: _reasonCtrl,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Neden tekrar gidiliyor?',
              ),
            ),
            TextField(
              key: const ValueKey('follow_up_dialog_parts'),
              controller: _partsCtrl,
              decoration: const InputDecoration(
                labelText: 'Gereken parça (varsa)',
              ),
            ),
            const SizedBox(height: 8),
            InputDecorator(
              decoration: InputDecoration(
                labelText: 'Atanacak teknisyen',
                helperText: _failed
                    ? 'Teknisyen listesi alınamadı; talep atanmadan açılır.'
                    : null,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int?>(
                  key: const ValueKey('follow_up_dialog_technician'),
                  value: _assignee,
                  isExpanded: true,
                  isDense: true,
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Atanmadı'),
                    ),
                    for (final t in _technicians)
                      DropdownMenuItem<int?>(
                        value: t.id,
                        child: Text(t.fullName),
                      ),
                  ],
                  onChanged: (v) => setState(() => _assignee = v),
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickDate,
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              icon: const Icon(Icons.event_outlined),
              label: Text(
                _date == null
                    ? 'Planlanan tarih (isteğe bağlı)'
                    : _dayFormat.format(_date!),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          key: const ValueKey('follow_up_dialog_save'),
          onPressed: () => Navigator.of(context).pop(
            FollowUpDraft(
              reason: _reasonCtrl.text,
              neededParts: _partsCtrl.text,
              assignedUserId: _assignee,
              scheduledDate: _date,
            ),
          ),
          child: const Text('Talep Aç'),
        ),
      ],
    );
  }
}

/// Servis detayında: servis sonucu, bu servisten açılan takip talepleri ve
/// (Servis yetkilisine) "Bu servisten yeni takip talebi oluştur".
class VisitResultCard extends StatefulWidget {
  final ServiceVisit visit;

  /// Takip talebi açabilir mi (Servis yetkisi)?
  final bool canWrite;

  /// Servis taleplerini görebilir mi? (Muhasebe göremez.)
  final bool canReadRequests;
  final int? currentUserId;
  final ServiceChainService chain;
  final UserAdminService users;

  const VisitResultCard({
    super.key,
    required this.visit,
    required this.canWrite,
    required this.canReadRequests,
    required this.chain,
    required this.users,
    this.currentUserId,
  });

  @override
  State<VisitResultCard> createState() => _VisitResultCardState();
}

class _VisitResultCardState extends State<VisitResultCard> {
  List<ServiceRequest>? _followUps;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!widget.canReadRequests) return;
    try {
      final list = await widget.chain.followUpsOf(widget.visit.id);
      if (mounted) setState(() => _followUps = list);
    } catch (_) {
      if (mounted) setState(() => _followUps = const []);
    }
  }

  Future<void> _create() async {
    final messenger = ScaffoldMessenger.of(context);
    final draft = await showFollowUpDialog(
      context,
      users: widget.users,
      defaultAssignee: widget.currentUserId,
    );
    if (draft == null || !mounted) return;
    setState(() => _creating = true);
    try {
      await widget.chain.createFollowUp(
        widget.visit.id,
        reason: draft.reason,
        neededParts: draft.neededParts,
        assignedUserId: draft.assignedUserId,
        scheduledDate: draft.scheduledDate,
      );
      messenger.showSnackBar(
        const SnackBar(content: Text('Takip talebi açıldı')),
      );
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(parseApiError(e))));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visit = widget.visit;
    final followUps = _followUps ?? const <ServiceRequest>[];
    return AppSectionCard(
      key: const ValueKey('visit_result_card'),
      icon: Icons.flag_outlined,
      title: 'Servis Sonucu',
      children: [
        Text(
          visit.serviceResultLabel ?? 'Sonuç girilmemiş (eski kayıt)',
          key: const ValueKey('visit_result_label'),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: visit.serviceResult == null ? AppTheme.textMedium : null,
          ),
        ),
        if ((visit.resultNote ?? '').trim().isNotEmpty)
          Text(visit.resultNote!.trim()),
        for (final r in followUps)
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              key: ValueKey('visit_follow_up_${r.id}'),
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              leading: const Icon(Icons.subdirectory_arrow_right),
              title: Text(r.title),
              subtitle: Text(
                [
                  r.statusLabel,
                  if ((r.neededParts ?? '').isNotEmpty)
                    'Parça: ${r.neededParts}',
                  if (r.scheduledDate != null)
                    _dayFormat.format(r.scheduledDate!.toLocal()),
                ].join(' · '),
              ),
              onTap: () => context.go('/service-requests/${r.id}'),
            ),
          ),
        if (widget.canWrite && visit.status == 'completed')
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('visit_create_follow_up'),
              onPressed: _creating ? null : _create,
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              icon: const Icon(Icons.event_repeat_outlined),
              label: const Text('Bu servisten yeni takip talebi oluştur'),
            ),
          ),
      ],
    );
  }
}

/// Takip talebinin detayında: neden tekrar gidiliyor? Önceki servisin
/// numarası, tarihi, sonucu, yapılan işlem ve gereken parça.
class PreviousVisitCard extends StatefulWidget {
  final ServiceRequest request;
  final ServiceChainService chain;
  final UserAdminService users;

  const PreviousVisitCard({
    super.key,
    required this.request,
    required this.chain,
    required this.users,
  });

  @override
  State<PreviousVisitCard> createState() => _PreviousVisitCardState();
}

class _PreviousVisitCardState extends State<PreviousVisitCard> {
  ServiceVisit? _visit;
  String? _assigneeName;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final visitId = widget.request.followUpOfVisitId;
    if (visitId != null) {
      widget.chain
          .visit(visitId)
          .then((v) {
            if (mounted) setState(() => _visit = v);
          })
          .catchError((Object _) {
            if (mounted) setState(() => _failed = true);
          });
    }
    final assignee = widget.request.assignedUserId;
    if (assignee != null) {
      widget.users
          .technicians()
          .then((list) {
            final name = list
                .where((t) => t.id == assignee)
                .firstOrNull
                ?.fullName;
            if (mounted) setState(() => _assigneeName = name);
          })
          .catchError((Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final visit = _visit;
    return AppSectionCard(
      key: const ValueKey('previous_visit_card'),
      icon: Icons.history,
      title: 'Neden Tekrar Gidiliyor?',
      children: [
        if ((request.description ?? '').trim().isNotEmpty)
          Text(request.description!.trim()),
        if ((request.neededParts ?? '').trim().isNotEmpty)
          Text(
            'Gereken parça: ${request.neededParts!.trim()}',
            key: const ValueKey('previous_visit_parts'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        if (request.assignedUserId != null)
          Text('Atanan: ${_assigneeName ?? 'Kişi #${request.assignedUserId}'}'),
        const Divider(),
        if (visit != null)
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              key: const ValueKey('previous_visit_row'),
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              title: Text(
                '${visit.serviceCode ?? 'Servis'} · '
                '${_dayTimeFormat.format((visit.actualDate ?? visit.scheduledDate).toLocal())}',
              ),
              subtitle: Text(
                [
                  visit.serviceResultLabel ?? 'Sonuç yok',
                  if ((visit.technicianName ?? '').isNotEmpty)
                    visit.technicianName!,
                  if ((visit.technicianNotes ?? '').trim().isNotEmpty)
                    'Yapılan işlem: ${visit.technicianNotes!.trim()}',
                ].join('\n'),
              ),
              onTap: () => context.go('/visits/${visit.id}'),
            ),
          )
        else
          Text(
            _failed ? 'Önceki servis okunamadı.' : 'Önceki servis yükleniyor…',
            style: const TextStyle(color: AppTheme.textMedium),
          ),
      ],
    );
  }
}

/// Müşteri kartında servis zinciri: servis → takip talebi → servis.
class CustomerServiceChainCard extends StatefulWidget {
  final int customerId;
  final bool canReadRequests;
  final ServiceChainService chain;

  const CustomerServiceChainCard({
    super.key,
    required this.customerId,
    required this.canReadRequests,
    required this.chain,
  });

  @override
  State<CustomerServiceChainCard> createState() =>
      _CustomerServiceChainCardState();
}

class _CustomerServiceChainCardState extends State<CustomerServiceChainCard> {
  List<ServiceChainEntry>? _entries;
  List<ServiceRequest> _openWithoutVisit = const [];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final visits = await widget.chain.visitsOf(widget.customerId);
      var requests = const <ServiceRequest>[];
      if (widget.canReadRequests) {
        try {
          requests = await widget.chain.requestsOf(widget.customerId);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _entries = buildServiceChain(visits, requests);
        _openWithoutVisit = [
          for (final r in requests)
            if (r.followUpOfVisitId == null &&
                const {'new', 'quoted', 'in_progress'}.contains(r.status))
              r,
        ];
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return AppSectionCard(
      key: const ValueKey('customer_service_chain'),
      icon: Icons.account_tree_outlined,
      title: 'Servis Geçmişi',
      children: [
        if (_failed)
          const Text(
            'Servis geçmişi alınamadı.',
            style: TextStyle(color: AppTheme.textMedium),
          )
        else if (entries == null)
          const Text(
            'Yükleniyor…',
            style: TextStyle(color: AppTheme.textMedium),
          )
        else if (entries.isEmpty && _openWithoutVisit.isEmpty)
          const Text(
            'Bu firmada servis kaydı yok.',
            style: TextStyle(color: AppTheme.textMedium),
          ),
        for (final r in _openWithoutVisit)
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              leading: const Icon(Icons.assignment_late_outlined),
              title: Text(r.title),
              subtitle: Text('Açık talep · ${r.statusLabel}'),
              onTap: () => context.go('/service-requests/${r.id}'),
            ),
          ),
        for (final e in entries ?? const <ServiceChainEntry>[]) ...[
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              key: ValueKey('customer_chain_visit_${e.visit.id}'),
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              leading: const Icon(Icons.build_circle_outlined),
              title: Text(
                '${e.visit.serviceCode ?? 'Servis'} · '
                '${_dayFormat.format((e.visit.actualDate ?? e.visit.scheduledDate).toLocal())}',
              ),
              subtitle: Text(
                [
                  e.visit.serviceResultLabel ?? e.visit.statusLabel,
                  if (e.previous != null)
                    '${e.previous!.serviceCode ?? 'önceki servis'} takibi',
                ].join(' · '),
              ),
              onTap: () => context.go('/visits/${e.visit.id}'),
            ),
          ),
          for (final r in e.followUps)
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: Material(
                type: MaterialType.transparency,
                child: ListTile(
                  key: ValueKey('customer_chain_request_${r.id}'),
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 48,
                  leading: const Icon(Icons.subdirectory_arrow_right),
                  title: Text(r.title),
                  subtitle: Text(
                    [
                      r.statusLabel,
                      if ((r.neededParts ?? '').isNotEmpty)
                        'Parça: ${r.neededParts}',
                    ].join(' · '),
                  ),
                  onTap: () => context.go('/service-requests/${r.id}'),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
