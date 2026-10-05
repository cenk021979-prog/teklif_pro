import 'package:flutter/material.dart';

import '../../../core/api_exception.dart';
import '../../../core/quantity_format.dart';
import '../../../services/service_settings_service.dart';
import '../../widgets/app_shell.dart';

/// TP-021: standart servis bedeli (KDV hariç, TL). Yeni ücretli servislerin
/// başlangıç değeridir; kaydedilmiş servislerdeki snapshot değişmez.
class ServiceFeeSettingsCard extends StatefulWidget {
  final ServiceSettingsService? service;

  const ServiceFeeSettingsCard({super.key, this.service});

  @override
  State<ServiceFeeSettingsCard> createState() => _ServiceFeeSettingsCardState();
}

class _ServiceFeeSettingsCardState extends State<ServiceFeeSettingsCard> {
  late final ServiceSettingsService _service =
      widget.service ?? ServiceSettingsService();
  final _ctrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _message;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final fee = await _service.getStandardFeeTry();
      if (mounted) _ctrl.text = formatQuantityInput(fee);
    } catch (error) {
      _setMessage('Ayar okunamadı: ${parseApiError(error)}', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _setMessage(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _error = error;
    });
  }

  Future<void> _save() async {
    final value = double.tryParse(_ctrl.text.trim().replaceAll(',', '.'));
    if (value == null || value < 0) {
      _setMessage('Geçerli bir tutar girin', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await _service.setStandardFeeTry(value);
      _ctrl.text = formatQuantityInput(saved);
      _setMessage('Kaydedildi. Yeni servislerde geçerli; eski servisler değişmez.');
    } catch (error) {
      _setMessage('Kaydedilemedi: ${parseApiError(error)}', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppSectionCard(
      icon: Icons.home_repair_service_outlined,
      title: 'Servis Ayarları',
      children: [
        TextField(
          key: const ValueKey('service_fee_setting'),
          controller: _ctrl,
          enabled: !_loading && !_saving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Standart servis bedeli (TL, KDV hariç)',
            helperText: 'Ücretli servis formunun başlangıç değeri',
          ),
        ),
        Row(
          children: [
            FilledButton(
              key: const ValueKey('service_fee_setting_save'),
              onPressed: _loading || _saving ? null : _save,
              child: const Text('Kaydet'),
            ),
            const SizedBox(width: 12),
            if (_message != null)
              Expanded(
                child: Text(
                  _message!,
                  style: TextStyle(
                    color: _error ? Theme.of(context).colorScheme.error : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
