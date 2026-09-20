import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../models/customer.dart';
import '../../providers/customer_provider.dart';

Future<Customer?> showQuickCustomerCreateDialog(
  BuildContext context, {
  String? initialCompanyName,
}) {
  return showDialog<Customer>(
    context: context,
    barrierDismissible: false,
    builder: (_) => QuickCustomerCreateDialog(
      initialCompanyName: initialCompanyName,
    ),
  );
}

class QuickCustomerCreateDialog extends StatefulWidget {
  final String? initialCompanyName;

  const QuickCustomerCreateDialog({
    super.key,
    this.initialCompanyName,
  });

  @override
  State<QuickCustomerCreateDialog> createState() =>
      _QuickCustomerCreateDialogState();
}

class _QuickCustomerCreateDialogState extends State<QuickCustomerCreateDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _companyCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _taxNumberCtrl;
  late final TextEditingController _taxOfficeCtrl;

  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _companyCtrl = TextEditingController(text: widget.initialCompanyName ?? '');
    _contactCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _emailCtrl = TextEditingController();
    _cityCtrl = TextEditingController();
    _taxNumberCtrl = TextEditingController();
    _taxOfficeCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _companyCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _taxNumberCtrl.dispose();
    _taxOfficeCtrl.dispose();
    super.dispose();
  }

  String? _trimOrNull(TextEditingController ctrl) {
    final t = ctrl.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    final payload = {
      'company_name': _companyCtrl.text.trim(),
      'contact_name': _trimOrNull(_contactCtrl),
      'phone': _trimOrNull(_phoneCtrl),
      'email': _trimOrNull(_emailCtrl),
      'city': _trimOrNull(_cityCtrl),
      'tax_number': _trimOrNull(_taxNumberCtrl),
      'tax_office': _trimOrNull(_taxOfficeCtrl),
    };

    try {
      final customer = await context.read<CustomerProvider>().create(payload);
      if (mounted) {
        Navigator.of(context).pop(customer);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = parseApiError(e);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEBF3FC),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.business_outlined,
                        color: Color(0xFF1B4D8C),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hızlı Müşteri Kaydı',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1B2A4A),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Teklife hemen eklemek için temel firma bilgilerini girin',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: Color(0xFFB91C1C),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: Color(0xFF991B1B),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _companyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Firma / Şirket Unvanı *',
                    hintText: 'Örn: Güde Güvenlik Sistemleri Ltd. Şti.',
                    prefixIcon: Icon(Icons.apartment_rounded),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Firma unvanı zorunludur' : null,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _contactCtrl,
                        decoration: const InputDecoration(
                          labelText: 'İlgili Kişi / Yetkili',
                          hintText: 'Örn: Ahmet Yılmaz',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextFormField(
                        controller: _phoneCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Telefon',
                          hintText: 'Örn: 0532 000 00 00',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _emailCtrl,
                        decoration: const InputDecoration(
                          labelText: 'E-posta',
                          hintText: 'ornek@sirket.com',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextFormField(
                        controller: _cityCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Şehir / İl',
                          hintText: 'Örn: İzmir',
                          prefixIcon: Icon(Icons.location_city_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _taxNumberCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Vergi No / T.C.',
                          hintText: '10 veya 11 hane',
                          prefixIcon: Icon(Icons.numbers_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextFormField(
                        controller: _taxOfficeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Vergi Dairesi',
                          hintText: 'Örn: Konak',
                          prefixIcon: Icon(Icons.account_balance_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.of(context).pop(),
                      child: const Text('İptal'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(_saving ? 'Kaydediliyor...' : 'Kaydet ve Seç'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
