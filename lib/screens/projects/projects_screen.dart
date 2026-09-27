import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../quotes/quote_pdf_preview_screen.dart';

import '../../core/api_exception.dart';
import '../../models/customer.dart';
import '../../models/project.dart';
import '../../models/quote.dart';
import '../../services/customer_service.dart';
import '../../services/project_service.dart';
import '../../services/quote_service.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  final _service = ProjectService();
  final _amount = NumberFormat('#,##0.00', 'tr_TR');
  List<Project> _projects = [];
  Project? _selected;
  bool _loading = true;
  bool _busy = false;
  bool _showArchived = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _service.list(includeInactive: _showArchived);
      if (!mounted) return;
      setState(() {
        _projects = result;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = parseApiError(error);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(parseApiError(error))));
  }

  Future<void> _change(Future<Project> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
    });
    try {
      final project = await operation();
      if (!mounted) return;
      setState(() {
        _selected = project;
      });
      await _load();
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _open(Project project) async {
    await _change(() => _service.get(project.id));
  }

  Future<void> _document(Project project) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final snapshot = await _service.document(project.id);
      if (!mounted) return;
      final user = context.read<AuthProvider>().user;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              QuotePdfPreviewScreen.project(document: snapshot, user: user),
        ),
      );
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([Project? project]) async {
    try {
      final customers = await CustomerService().list();
      if (!mounted) return;
      if (customers.isEmpty && project == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Önce bir müşteri kaydı oluşturun.')),
        );
        return;
      }
      final payload = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (context) =>
            _ProjectForm(customers: customers, project: project),
      );
      if (payload == null || !mounted) return;
      await _change(
        () => project == null
            ? _service.create(payload)
            : _service.update(project.id, payload),
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _attach(Project project) async {
    try {
      final quotes = await QuoteService().list();
      if (!mounted) return;
      final linked = project.sections.map((section) => section.quoteId).toSet();
      final candidates = quotes
          .where(
            (quote) =>
                quote.customerId == project.customerId &&
                !linked.contains(quote.id),
          )
          .toList();
      final choice = await showDialog<({int quoteId, String title})>(
        context: context,
        builder: (context) => _AttachQuoteDialog(quotes: candidates),
      );
      if (choice == null || !mounted) return;
      await _change(
        () => _service.attach(project.id, choice.quoteId, choice.title),
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _rename(Project project, ProjectSection section) async {
    final title = await showDialog<String>(
      context: context,
      builder: (context) =>
          _SectionTitleDialog(initialValue: section.sectionTitle),
    );
    if (title != null && mounted) {
      await _change(() => _service.rename(project.id, section.quoteId, title));
    }
  }

  Future<void> _detach(Project project, ProjectSection section) async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Alt teklifi projeden ayır',
      message:
          '${section.sectionTitle} proje toplamından çıkarılacak. Teklif kaydı korunur.',
      confirmLabel: 'Projeden Ayır',
    );
    if (confirmed && mounted) {
      await _change(() => _service.detach(project.id, section.quoteId));
    }
  }

  Future<void> _archive(Project project) async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Projeyi arşivle',
      message:
          '${project.title} arşive taşınacak. Alt teklifler ve bağlantıları korunur.',
      confirmLabel: 'Arşivle',
    );
    if (!confirmed || !mounted) return;
    await _change(() async {
      await _service.archive(project.id);
      return _service.get(project.id);
    });
  }

  void _move(Project project, int index, int offset) {
    final ids = project.sections.map((section) => section.quoteId).toList();
    final id = ids.removeAt(index);
    ids.insert(index + offset, id);
    _change(() => _service.reorder(project.id, ids));
  }

  @override
  Widget build(BuildContext context) {
    final project = _selected;
    return Scaffold(
      appBar: AppOperationAppBar(
        title: project?.title ?? 'Projeler',
        parentTitle: project == null ? 'Panel' : 'Projeler',
        onBack: project == null
            ? null
            : () => setState(() {
                _selected = null;
              }),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            onPressed: _busy
                ? null
                : () {
                    if (project == null) {
                      _load();
                    } else {
                      _open(project);
                    }
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading && project == null
          ? const Center(child: CircularProgressIndicator())
          : AppScrollableBody(
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (project == null)
                  ..._listContent()
                else
                  ..._projectContent(project),
              ],
            ),
    );
  }

  List<Widget> _listContent() => [
    AppPageIntro(
      title: 'Projeler ve Alt Teklifler',
      subtitle:
          'Kamera, interkom ve diğer sistem tekliflerini müşteri projesinde bir araya getirin.',
      icon: Icons.account_tree_outlined,
      supporting: FilledButton.icon(
        onPressed: _busy ? null : () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Yeni Proje'),
      ),
    ),
    const SizedBox(height: 16),
    SwitchListTile(
      title: const Text('Arşivlenen projeleri göster'),
      value: _showArchived,
      onChanged: _busy
          ? null
          : (value) {
              setState(() {
                _showArchived = value;
              });
              _load();
            },
    ),
    if (_error != null)
      Card(
        child: Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
      ),
    if (_projects.isEmpty && _error == null)
      const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Henüz proje yok. Yeni Proje ile başlayabilirsiniz.'),
      ),
    for (final project in _projects)
      Card(
        child: ListTile(
          leading: Icon(
            project.isActive ? Icons.folder_outlined : Icons.archive_outlined,
          ),
          title: Text(project.title),
          subtitle: Text(
            '${project.customerCompanyName} • ${project.statusLabel}${project.isActive ? '' : ' • Arşiv'}\n'
            '${project.includedQuoteCount} alt teklif • ${_amount.format(project.totalAmountUsd)} USD karşılığı • ${_amount.format(project.totalAmount)} TL',
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: _busy ? null : () => _open(project),
        ),
      ),
  ];

  List<Widget> _projectContent(Project project) => [
    AppPageIntro(
      title: project.title,
      subtitle:
          '${project.customerCompanyName} • ${project.statusLabel}${project.isActive ? '' : ' • Arşiv'}',
      icon: Icons.account_tree_outlined,
      supporting: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.tonalIcon(
            onPressed: _busy || project.includedQuoteCount == 0
                ? null
                : () => _document(project),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Proje PDF / Proforma'),
          ),
          if (project.isActive) ...[
            FilledButton.icon(
              onPressed: _busy ? null : () => _attach(project),
              icon: const Icon(Icons.add_link),
              label: const Text('Alt Teklif Ekle'),
            ),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _edit(project),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Düzenle'),
            ),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _archive(project),
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Arşivle'),
            ),
          ] else
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _change(
                      () => _service.update(project.id, {'is_active': true}),
                    ),
              icon: const Icon(Icons.unarchive_outlined),
              label: const Text('Arşivden Geri Al'),
            ),
        ],
      ),
    ),
    if ((project.description ?? '').isNotEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(project.description!),
      ),
    const SizedBox(height: 16),
    Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'KDV Dahil Proje Toplamı',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              '${_amount.format(project.totalAmountUsd)} USD karşılığı',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('${_amount.format(project.totalAmount)} TL'),
            const SizedBox(height: 12),
            Text(project.totalsNote),
            if (project.missingExchangeRateCount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${project.missingExchangeRateCount} alt teklifin kuru eksik; TL toplamı eksiktir.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (project.excludedQuoteCount > 0)
              Text(
                '${project.excludedQuoteCount} pasif teklif toplam dışındadır.',
              ),
          ],
        ),
      ),
    ),
    const SizedBox(height: 16),
    if (project.sections.isEmpty)
      const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Bu projeye henüz alt teklif bağlanmadı.'),
      ),
    for (var index = 0; index < project.sections.length; index++)
      _sectionCard(project, index),
  ];

  Widget _sectionCard(Project project, int index) {
    final section = project.sections[index];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${index + 1}. ${section.sectionTitle}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('${section.quoteCode} • ${section.quoteTitle}'),
            Text(
              '${Quote.statusLabels[section.quoteStatus] ?? section.quoteStatus}${section.includedInTotals ? '' : ' • Pasif, toplam dışında'}',
            ),
            const SizedBox(height: 8),
            Text(
              '${_amount.format(section.totalAmountUsd)} USD karşılığı • ${_amount.format(section.totalAmount)} TL',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                if (section.includedInTotals)
                  TextButton.icon(
                    onPressed: () => context.push('/quotes/${section.quoteId}'),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Teklifi Aç'),
                  ),
                if (project.isActive) ...[
                  IconButton(
                    tooltip: 'Yukarı Taşı',
                    onPressed: _busy || index == 0
                        ? null
                        : () => _move(project, index, -1),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                  IconButton(
                    tooltip: 'Aşağı Taşı',
                    onPressed: _busy || index == project.sections.length - 1
                        ? null
                        : () => _move(project, index, 1),
                    icon: const Icon(Icons.arrow_downward),
                  ),
                  IconButton(
                    tooltip: 'Bölüm Adını Düzenle',
                    onPressed: _busy ? null : () => _rename(project, section),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : () => _detach(project, section),
                    icon: const Icon(Icons.link_off),
                    label: const Text('Projeden Ayır'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProjectForm extends StatefulWidget {
  final List<Customer> customers;
  final Project? project;
  const _ProjectForm({required this.customers, this.project});
  @override
  State<_ProjectForm> createState() => _ProjectFormState();
}

class _ProjectFormState extends State<_ProjectForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.project?.title,
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.project?.description,
  );
  late int? _customerId = widget.project?.customerId;
  late String _status = widget.project?.status ?? 'draft';
  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.project == null ? 'Yeni Proje' : 'Projeyi Düzenle'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.project == null)
                DropdownButtonFormField<int>(
                  initialValue: _customerId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Müşteri'),
                  items: widget.customers
                      .map(
                        (customer) => DropdownMenuItem(
                          value: customer.id,
                          child: Text(
                            customer.companyName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() {
                    _customerId = value;
                  }),
                  validator: (value) => value == null ? 'Müşteri seçin' : null,
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(widget.project!.customerCompanyName),
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Proje Adı'),
                maxLength: 255,
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Proje adı girin' : null,
              ),
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'Açıklama'),
                minLines: 2,
                maxLines: 4,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Durum'),
                items: Project.statusLabels.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() {
                  _status = value!;
                }),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Vazgeç'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, <String, dynamic>{
              'customer_id': _customerId,
              'title': _title.text.trim(),
              'description': _description.text.trim(),
              'status': _status,
            });
          }
        },
        child: const Text('Kaydet'),
      ),
    ],
  );
}

class _AttachQuoteDialog extends StatefulWidget {
  final List<Quote> quotes;
  const _AttachQuoteDialog({required this.quotes});
  @override
  State<_AttachQuoteDialog> createState() => _AttachQuoteDialogState();
}

class _AttachQuoteDialogState extends State<_AttachQuoteDialog> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  int? _quoteId;
  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Alt Teklif Ekle'),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.quotes.isEmpty)
                const Text('Bu müşteriye ait bağlanabilecek aktif teklif yok.')
              else ...[
                const Text(
                  'Seçilen teklif fiyatları ve kendi kur bilgisiyle proje toplamına katılır.',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _quoteId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Teklif'),
                  items: widget.quotes
                      .map(
                        (quote) => DropdownMenuItem(
                          value: quote.id,
                          child: Text(
                            '${quote.quoteCode ?? '#${quote.id}'} • ${quote.title} • ${quote.statusLabel}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    setState(() {
                      _quoteId = value;
                    });
                    if (_title.text.isEmpty) {
                      _title.text = widget.quotes
                          .firstWhere((quote) => quote.id == value)
                          .title;
                    }
                  },
                  validator: (value) => value == null ? 'Teklif seçin' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _title,
                  maxLength: 255,
                  decoration: const InputDecoration(
                    labelText: 'Bölüm Adı',
                    hintText: 'Örn. Kamera Sistemi',
                  ),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Bölüm adı girin' : null,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Vazgeç'),
      ),
      if (widget.quotes.isNotEmpty)
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, (
                quoteId: _quoteId!,
                title: _title.text.trim(),
              ));
            }
          },
          child: const Text('Projeye Ekle'),
        ),
    ],
  );
}

class _SectionTitleDialog extends StatefulWidget {
  final String initialValue;
  const _SectionTitleDialog({required this.initialValue});
  @override
  State<_SectionTitleDialog> createState() => _SectionTitleDialogState();
}

class _SectionTitleDialogState extends State<_SectionTitleDialog> {
  final _form = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initialValue);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Bölüm Adını Düzenle'),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _controller,
        maxLength: 255,
        validator: (value) =>
            (value ?? '').trim().isEmpty ? 'Bölüm adı girin' : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Vazgeç'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, _controller.text.trim());
          }
        },
        child: const Text('Kaydet'),
      ),
    ],
  );
}
