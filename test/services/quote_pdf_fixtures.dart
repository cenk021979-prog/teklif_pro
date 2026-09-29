import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/models/user.dart';

/// Gerçek kataloğa benzeyen (marka/model/kısa ad + teknik satırlar) örnek kalemler.
const _samples = <({String code, String desc, String tech, double usd})>[
  (
    code: 'DS-2CD1023G2-LIUF',
    desc: '2MP Fixed Bullet Network Kamera',
    tech:
        'Harici kullanım, IP67, 2.8 mm sabit lens, 30 m IR, H.265+, PoE, dahili mikrofon',
    usd: 55,
  ),
  (
    code: 'DS-7608NI-Q2/8P',
    desc: '8 Kanal 8 PoE 2 SATA H.265+ NVR Kayıt Cihazı',
    tech:
        'Bant genişliği 80 Mbps kayıt / 80 Mbps izleme, 4K HDMI çıkış, 2 SATA desteği',
    usd: 185,
  ),
  (
    code: 'DS-2CE10DF0T-PF',
    desc: '2 MP ColorVu Analog Kamera',
    tech: '',
    usd: 32.5,
  ),
  (
    code: 'ST4000VX016',
    desc: 'Seagate SkyHawk 4 TB Güvenlik Diski',
    tech: '',
    usd: 118,
  ),
  (code: 'CAT6-305', desc: 'CAT6 UTP Kablo 305 m Bobin', tech: '', usd: 96),
  (
    code: 'MONTAJ-01',
    desc: 'Montaj ve devreye alma hizmeti',
    tech:
        'Kablolama, kamera açı/odak ayarları, kayıt cihazı kurulumu ve uzaktan erişim yapılandırması dahildir.',
    usd: 14,
  ),
];

/// [items] adet kalemli teklif. [longText] uzun teknik satır/açıklama ekler,
/// [eur] bazı kalemleri EUR yapar, [showVat] KDV kolonunu/toplamlarını açar.
Quote pdfFixtureQuote({
  required int items,
  bool longText = false,
  bool eur = false,
  bool showVat = true,
  double rate = 38,
  String company = 'Örnek Lojistik ve Depolama Anonim Şirketi',
  bool legacyBlankSnapshot = false,
  String terms =
      'Fiyatlar peşin ödeme için geçerlidir. Montaj hizmeti ürün teslimini takiben planlanır.',
}) {
  final list = <QuoteItem>[];
  var subUsd = 0.0;
  var vatUsd = 0.0;
  for (var i = 0; i < items; i++) {
    final s = _samples[i % _samples.length];
    final isEur = eur && i % 3 == 1;
    final qty = (i % 4) + 1;
    final desc = [
      s.desc,
      if (s.tech.isNotEmpty && (longText || i % 2 == 0)) s.tech,
      if (longText && i % 3 == 0)
        'Üretici garantisi 2 yıldır. Bu kalem için proje kapsamında ek aksesuar ve bağlantı malzemesi ayrıca listelenmiştir.',
    ].join('\n');
    final unitUsd = isEur ? s.usd * 1.09 : s.usd;
    final net = unitUsd * qty;
    final vat = net * 0.20;
    subUsd += net;
    vatUsd += vat;
    list.add(
      QuoteItem(
        productCode: s.code,
        description: desc,
        quantity: qty.toDouble(),
        unit: i % 5 == 4 ? 'Metre' : 'Adet',
        priceCurrency: isEur ? 'EUR' : 'USD',
        sourceListPrice: isEur ? s.usd : s.usd,
        sourceUnitPrice: isEur ? s.usd : s.usd,
        sourceTotalPrice: s.usd * qty,
        unitPriceUsd: unitUsd,
        discountRate: 0,
        unitPrice: unitUsd * rate,
        vatRate: 20,
        totalPriceUsd: net + vat,
        totalPrice: (net + vat) * rate,
      ),
    );
  }
  return Quote(
    id: 4200 + items,
    customerId: 1,
    quoteCode: 'GUDE2609291${items.toString().padLeft(3, '0')}-R1',
    revisionNumber: 1,
    title: 'Güvenlik Kamera Sistemi Teklifi',
    // Legacy teklif: snapshot alanları null / boş / yalnız boşluk.
    customerCompanyName: legacyBlankSnapshot ? null : company,
    customerContactName: legacyBlankSnapshot ? '' : 'Ahmet Yılmaz',
    customerPhone: legacyBlankSnapshot ? '   ' : '0555 111 22 33',
    customerEmail: legacyBlankSnapshot ? null : 'ahmet@ornek-lojistik.com',
    customerAddress: legacyBlankSnapshot
        ? null
        : 'Organize Sanayi Bölgesi 12. Cadde No: 34 Kat: 2 Daire: 5, Başakşehir / İstanbul',
    customerTaxOffice: legacyBlankSnapshot ? null : 'Başakşehir',
    customerTaxNumber: legacyBlankSnapshot ? '' : '1234567890',
    subtotalUsd: subUsd,
    subtotal: subUsd * rate,
    vatTotalUsd: vatUsd,
    vatTotal: vatUsd * rate,
    totalAmountUsd: subUsd + vatUsd,
    totalAmount: (subUsd + vatUsd) * rate,
    exchangeRate: rate,
    exchangeRateDate: DateTime(2026, 9, 29),
    exchangeRateSource: 'TCMB',
    eurExchangeRate: eur ? 41.4 : null,
    eurExchangeRateDate: eur ? DateTime(2026, 9, 29) : null,
    eurExchangeRateSource: eur ? 'TCMB' : null,
    status: 'draft',
    issuedAt: DateTime(2026, 9, 29),
    validUntil: DateTime(2026, 10, 13),
    deliveryTime: '3-5 iş günü',
    paymentTerms: '%50 peşin, kalan teslimatta',
    termsAndConditions: terms,
    pricesIncludeVat: false,
    showVat: showVat,
    notes: 'Kablo mesafesi azami 80 metre kabul edilmiştir.',
    createdAt: DateTime(2026, 9, 29),
    items: list,
  );
}

const pdfFixtureCustomer = Customer(
  id: 1,
  fullName: 'Canlı Kart Adı A.Ş.',
  contactName: 'Canlı Yetkili',
  phone: '0000 000 00 00',
  email: 'canli@example.com',
  address: 'Canlı Adres',
  taxOffice: 'Canlı VD',
  taxNumber: '0000000000',
);

final pdfFixtureUser = User(
  id: 1,
  email: 'info@gude.example',
  fullName: 'Cenk Yönetici',
  phone: '0216 000 00 00',
  companyName: 'Güde Teknoloji',
);

/// Ölçüm senaryoları: ad → teklif.
Map<String, Quote> pdfScenarios() => {
  'kisa_3': pdfFixtureQuote(items: 3),
  'orta_15': pdfFixtureQuote(items: 15),
  'uzun_45': pdfFixtureQuote(items: 45, longText: true),
  'karma_kur_12': pdfFixtureQuote(items: 12, eur: true),
  'kdvsiz_15': pdfFixtureQuote(items: 15, showVat: false),
  'uzun_sartlar_8': pdfFixtureQuote(
    items: 8,
    terms:
        'Teklif kapsamında yer almayan her türlü ek iş ve malzeme ayrıca fiyatlandırılır. ' *
        12,
  ),
};
