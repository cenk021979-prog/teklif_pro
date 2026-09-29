import '../models/customer.dart';
import 'product_search.dart';

/// Şirket türü / genel ek sözcükleri: benzerlik karşılaştırmasında yok sayılır.
const _companySuffixTokens = {
  'a',
  's',
  'as',
  'anonim',
  'sirketi',
  'sirket',
  'ltd',
  'limited',
  'sti',
  'tic',
  'ticaret',
  'san',
  'sanayi',
  've',
  'ins',
  'insaat',
  'dis',
  'paz',
  'pazarlama',
  'hiz',
  'hizmetleri',
  'org',
  'inc',
  'co',
  'gmbh',
};

/// Türkçe harfleri katlar, noktalamayı ve şirket türü eklerini atar.
/// "Güde Teknoloji Ltd. Şti." → "gude teknoloji"
String normalizeCompanyName(String value) {
  final folded = normalizeProductSearch(
    value,
  ).replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  return folded
      .split(' ')
      .where((t) => t.isNotEmpty && !_companySuffixTokens.contains(t))
      .join(' ');
}

/// Yeni firma adına benzeyen kayıtlı firmalar (en benzeri önce, en çok [limit]).
/// Birebir aynı vergi numarası her zaman en güçlü eşleşmedir.
List<Customer> findSimilarCustomers(
  String name,
  Iterable<Customer> customers, {
  String? taxNumber,
  int limit = 3,
}) {
  final target = normalizeCompanyName(name);
  final tax = taxNumber?.trim() ?? '';
  if (target.isEmpty && tax.isEmpty) return const [];
  final targetTokens = target.split(' ').where((t) => t.isNotEmpty).toSet();

  int? score(Customer customer) {
    if (tax.isNotEmpty && customer.taxNumber?.trim() == tax) return 0;
    if (target.isEmpty) return null;
    final other = normalizeCompanyName(customer.companyName);
    if (other.isEmpty) return null;
    if (other == target) return 1;
    if (target.length >= 4 &&
        other.length >= 4 &&
        (other.contains(target) || target.contains(other))) {
      return 2;
    }
    final otherTokens = other.split(' ').where((t) => t.isNotEmpty).toSet();
    final shared = targetTokens.intersection(otherTokens);
    final union = targetTokens.union(otherTokens);
    if (shared.any((t) => t.length >= 4) &&
        union.isNotEmpty &&
        shared.length / union.length >= 0.5) {
      return 3;
    }
    return null;
  }

  final scored = <(int, Customer)>[
    for (final customer in customers)
      if (score(customer) case final s?) (s, customer),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final entry in scored.take(limit)) entry.$2];
}

/// Firma arama kutusu: ad, kod, yetkili, telefon ve vergi no ile arar.
List<Customer> searchCustomers(
  Iterable<Customer> customers,
  String query, {
  int limit = 30,
}) {
  final tokens = normalizeProductSearch(
    query.trim(),
  ).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty) return const [];
  final matches =
      customers.where((customer) {
        final text = normalizeProductSearch(
          [
            customer.companyName,
            customer.customerCode ?? '',
            customer.contactName ?? '',
            customer.phone ?? '',
            customer.taxNumber ?? '',
          ].join(' '),
        );
        return tokens.every(text.contains);
      }).toList()..sort(
        (a, b) => normalizeProductSearch(
          a.companyName,
        ).compareTo(normalizeProductSearch(b.companyName)),
      );
  return matches.take(limit).toList();
}
