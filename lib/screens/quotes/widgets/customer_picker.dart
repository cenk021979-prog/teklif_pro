import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/app_theme.dart';
import '../../../core/customer_match.dart';
import '../../../models/customer.dart';
import '../../../providers/customer_provider.dart';
import 'product_search_field.dart' show SearchFocusRequest;

/// Teklif formunda firma arama alanı + "Yeni Firma" düğmesi.
class CustomerSearchField extends StatefulWidget {
  final List<Customer> customers;
  final Customer? selected;
  final ValueChanged<Customer> onSelected;
  final VoidCallback onCreateNew;
  final SearchFocusRequest? focusRequest;
  final String? errorText;

  const CustomerSearchField({
    super.key,
    required this.customers,
    required this.selected,
    required this.onSelected,
    required this.onCreateNew,
    this.focusRequest,
    this.errorText,
  });

  @override
  State<CustomerSearchField> createState() => _CustomerSearchFieldState();
}

class _CustomerSearchFieldState extends State<CustomerSearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.selected?.companyName ?? '',
  );
  final FocusNode _focus = FocusNode();
  final GlobalKey _fieldSubtree = GlobalKey();

  void _openOptions() {
    _focus.requestFocus();
    if (widget.selected != null &&
        _controller.text == widget.selected!.companyName) {
      _controller.clear();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = _fieldSubtree.currentContext;
      if (mounted && _focus.hasFocus && field != null) {
        Actions.maybeInvoke(field, const AutocompleteFirstOptionIntent());
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
    widget.focusRequest?.addListener(_requestFocus);
  }

  void _requestFocus() => _openOptions();

  @override
  void didUpdateWidget(covariant CustomerSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusRequest != widget.focusRequest) {
      oldWidget.focusRequest?.removeListener(_requestFocus);
      widget.focusRequest?.addListener(_requestFocus);
    }
    if (oldWidget.selected?.id != widget.selected?.id && !_focus.hasFocus) {
      _controller.text = widget.selected?.companyName ?? '';
    }
  }

  void _onFocusChange() {
    if (_focus.hasFocus) {
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    } else {
      _controller.text = widget.selected?.companyName ?? '';
    }
  }

  @override
  void dispose() {
    widget.focusRequest?.removeListener(_requestFocus);
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  Iterable<Customer> _options(TextEditingValue value) {
    final query = value.text.trim();
    if (query.isEmpty || query == widget.selected?.companyName) {
      return widget.customers;
    }
    return searchCustomers(widget.customers, query);
  }

  @override
  Widget build(BuildContext context) {
    final field = RawAutocomplete<Customer>(
      textEditingController: _controller,
      focusNode: _focus,
      displayStringForOption: (customer) => customer.companyName,
      optionsBuilder: _options,
      onSelected: widget.onSelected,
      fieldViewBuilder: (context, controller, focusNode, onSubmit) {
        return Builder(
          key: _fieldSubtree,
          builder: (_) => TextField(
            onTap: _openOptions,
            key: const ValueKey('quote_customer_field'),
            controller: controller,
            focusNode: focusNode,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => onSubmit(),
            decoration: InputDecoration(
              labelText: widget.selected == null ? 'Firma' : 'Seçili firma',
              hintText: 'Firma adı, kod veya telefon',
              prefixIcon: const Icon(Icons.business_outlined),
              errorText: widget.errorText,
            ),
          ),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final customer = options.elementAt(index);
                  final highlighted =
                      AutocompleteHighlightedOption.of(context) == index;
                  final detail = [
                    customer.contactName,
                    customer.phone,
                  ].whereType<String>().where((v) => v.isNotEmpty);
                  return InkWell(
                    onTap: () => onSelected(customer),
                    child: Container(
                      color: highlighted
                          ? AppTheme.primary.withValues(alpha: 0.10)
                          : null,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            customer.companyName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (detail.isNotEmpty)
                            Text(
                              detail.join('  •  '),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textMedium,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
    final actions = Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        TextButton(
          onPressed: _openOptions,
          child: Text(widget.selected == null ? 'Firma seç' : 'Değiştir'),
        ),
        FilledButton.tonalIcon(
          key: const ValueKey('quote_new_customer_button'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: widget.onCreateNew,
          icon: const Icon(Icons.add_business_outlined, size: 18),
          label: const Text('Yeni Firma'),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560 ||
            MediaQuery.textScalerOf(context).scale(14) > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              Align(alignment: Alignment.centerRight, child: actions),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: field),
            const SizedBox(width: 8),
            actions,
          ],
        );
      },
    );
  }
}

/// Formdan çıkmadan yeni firma ekler. Kaydedilen (veya benzer listeden
/// seçilen) firmayı döndürür; vazgeçilirse null.
Future<Customer?> showQuickCustomerDialog(
  BuildContext context, {
  String initialName = '',
}) {
  return showDialog<Customer>(
    context: context,
    builder: (_) => _QuickCustomerDialog(initialName: initialName),
  );
}

class _QuickCustomerDialog extends StatefulWidget {
  final String initialName;

  const _QuickCustomerDialog({required this.initialName});

  @override
  State<_QuickCustomerDialog> createState() => _QuickCustomerDialogState();
}

class _QuickCustomerDialogState extends State<_QuickCustomerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nameCtrl = TextEditingController(text: widget.initialName);
  final _contactCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _taxOfficeCtrl = TextEditingController();
  final _taxNumberCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _contactCtrl,
      _phoneCtrl,
      _emailCtrl,
      _addressCtrl,
      _taxOfficeCtrl,
      _taxNumberCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _trim(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  List<Customer> get _similar => findSimilarCustomers(
    _nameCtrl.text,
    context.read<CustomerProvider>().items,
    taxNumber: _taxNumberCtrl.text,
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final customer = await context.read<CustomerProvider>().create(
        {
          'full_name': _nameCtrl.text.trim(),
          'contact_name': _trim(_contactCtrl),
          'phone': _trim(_phoneCtrl),
          'email': _trim(_emailCtrl),
          'address': _trim(_addressCtrl),
          'tax_office': _trim(_taxOfficeCtrl),
          'tax_number': _trim(_taxNumberCtrl),
        }..removeWhere((_, v) => v == null),
      );
      if (mounted) Navigator.of(context).pop(customer);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _friendlyError(e);
      });
    }
  }

  /// Teknik backend metnini kullanıcıya göstermez.
  String _friendlyError(Object error) {
    if (error is DioException && error.response?.statusCode == 409) {
      final detail = '${error.response?.data}'.toLowerCase();
      return detail.contains('vergi')
          ? 'Bu vergi numarasıyla kayıtlı bir firma zaten var. Aşağıdan mevcut firmayı seçebilirsiniz.'
          : 'Bu isimde kayıtlı bir firma zaten var. Aşağıdan mevcut firmayı seçebilirsiniz.';
    }
    return 'Firma kaydedilemedi. Bağlantıyı kontrol edip tekrar deneyin.';
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    bool autofocus = false,
    int maxLines = 1,
    TextInputType? keyboard,
  }) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      maxLines: maxLines,
      keyboardType: keyboard,
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (_) => setState(() {}),
      validator: required
          ? (v) => (v ?? '').trim().isEmpty ? 'Firma adı zorunlu' : null
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final similar = _similar;
    return AlertDialog(
      title: const Text('Yeni Firma'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(_nameCtrl, 'Firma Adı', required: true, autofocus: true),
                if (similar.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _SimilarCustomers(
                    customers: similar,
                    onPick: (c) => Navigator.of(context).pop(c),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _field(_contactCtrl, 'Yetkili')),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _field(
                        _phoneCtrl,
                        'Telefon',
                        keyboard: TextInputType.phone,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _field(
                  _emailCtrl,
                  'E-posta',
                  keyboard: TextInputType.emailAddress,
                ),
                const SizedBox(height: 10),
                _field(_addressCtrl, 'Adres', maxLines: 2),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _field(_taxOfficeCtrl, 'Vergi Dairesi')),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _field(
                        _taxNumberCtrl,
                        'Vergi No',
                        keyboard: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    key: const ValueKey('quick_customer_error'),
                    style: const TextStyle(
                      color: AppTheme.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          key: const ValueKey('quick_customer_save'),
          onPressed: _saving ? null : _save,
          child: Text(similar.isEmpty ? 'Kaydet' : 'Yine de Kaydet'),
        ),
      ],
    );
  }
}

class _SimilarCustomers extends StatelessWidget {
  final List<Customer> customers;
  final ValueChanged<Customer> onPick;

  const _SimilarCustomers({required this.customers, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('quick_customer_similar'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFFCC80)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Benzer kayıtlı firma var:',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          for (final customer in customers)
            Row(
              children: [
                Expanded(
                  child: Text(
                    customer.companyName,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () => onPick(customer),
                  child: const Text('Bunu Seç'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
