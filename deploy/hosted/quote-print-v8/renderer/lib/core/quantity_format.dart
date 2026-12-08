import 'package:intl/intl.dart';

/// Ortak miktar biçimi (teklif, servis, fatura).
///
/// Tam sayı ondalıksız, kesirli değer Türkçe virgülle ve sondaki sıfırlar
/// olmadan yazılır: 1.00 → `1`, 1.50 → `1,5`, 2.25 → `2,25`. Birim verilirse
/// arkasına eklenir: `1,5 m`, `2,25 kg`.
final NumberFormat _display = NumberFormat('#,##0.###', 'tr_TR');

/// Form alanı için: binlik ayraç yok, çünkü alanlar virgülü noktaya çevirip
/// ayrıştırır (`1234,5` → 1234.5).
final NumberFormat _input = NumberFormat('0.###', 'tr_TR');

String formatQuantity(num value, {String? unit}) {
  final text = _display.format(value);
  final cleanUnit = unit?.trim() ?? '';
  return cleanUnit.isEmpty ? text : '$text $cleanUnit';
}

String formatQuantityInput(num value) => _input.format(value);
