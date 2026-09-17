class Product {
  final int id;
  final String name;
  final String productType;
  final String sku;
  final String? barcode;
  final String? category;
  final String? subCategory;
  final String? deviceType;
  final String? technology;
  final String? brand;
  final String unit;
  final double servicePriceUsd;
  final double sitePriceUsd;
  final String priceCurrency;
  final double vatRate;
  final bool trackInventory;
  final double stockQuantity;
  final double reorderLevel;
  final String? description;
  final bool isActive;
  final DateTime createdAt;

  const Product({
    required this.id,
    required this.name,
    required this.productType,
    required this.sku,
    this.barcode,
    this.category,
    this.subCategory,
    this.deviceType,
    this.technology,
    this.brand,
    required this.unit,
    required this.servicePriceUsd,
    required this.sitePriceUsd,
    required this.priceCurrency,
    required this.vatRate,
    required this.trackInventory,
    required this.stockQuantity,
    required this.reorderLevel,
    this.description,
    required this.isActive,
    required this.createdAt,
  });

  // ── Ürün tipi etiketleri ─────────────────────────────────────────────────
  static const Map<String, String> typeLabels = {
    'inventory': 'Stoklu Ürün',
    'service': 'Hizmet',
    'consumable': 'Sarf Malzeme',
    'spare_part': 'Yedek Parça',
  };

  // ── Güvenlik sistemleri sınıflandırma taksonomisi ────────────────────────
  // category → List<subCategory>
  static const Map<String, List<String>> subCategories = {
    'Kamera': ['IP', 'Analog', 'HD-TVI', 'AHD', 'CVI', 'Hibrit'],
    'Kayıt Cihazı': ['NVR', 'DVR', 'Hibrit DVR', 'NAS'],
    'Alarm': ['Merkezi Alarm', 'Perimeter', 'Yangın Alarm'],
    'Geçiş Kontrol': ['Kart Okuyucu', 'Biyometrik', 'Turnike', 'Bariyer', 'Kapı Kontrol'],
    'Ağ / Network': ['PoE Switch', 'Switch', 'Router', 'Kablo', 'SFP / Fiber'],
    'Ses Sistemi': ['Hoparlör', 'Amplifikatör', 'Mikrofon', 'Ön Amplifikatör'],
    'İnterkom': ['Video Kapı', 'Sesli Kapı', 'İç Ünite', 'Merkez'],
    'Güç Kaynağı': ['UPS', 'Şarjlı Güç Kaynağı', 'Sabit Güç Kaynağı', 'Akü'],
    'Montaj Malzeme': ['Kablo Kanalı', 'Boru', 'Askı', 'Kutu', 'Konnektör'],
    'Yazılım / Lisans': ['VMS', 'İzleme Lisansı', 'Entegrasyon', 'Destek'],
  };

  // subCategory → List<deviceType>
  static const Map<String, List<String>> deviceTypes = {
    'IP': ['Bullet', 'Dome', 'PTZ', 'Fisheye', 'Turret', 'Box', 'Mini Dome'],
    'Analog': ['Bullet', 'Dome', 'PTZ', 'Box'],
    'HD-TVI': ['Bullet', 'Dome', 'PTZ', 'Box'],
    'AHD': ['Bullet', 'Dome', 'PTZ'],
    'CVI': ['Bullet', 'Dome', 'PTZ'],
    'Hibrit': ['Bullet', 'Dome'],
    'NVR': ['4 Kanal', '8 Kanal', '16 Kanal', '32 Kanal', '64 Kanal'],
    'DVR': ['4 Kanal', '8 Kanal', '16 Kanal', '32 Kanal'],
    'Hibrit DVR': ['4 Kanal', '8 Kanal', '16 Kanal'],
    'Merkezi Alarm': ['Panel', 'Dedektör PIR', 'Dedektör MW', 'Dedektör Çift', 'Siren', 'Klavye'],
    'Perimeter': ['Aktif Kızılötesi', 'Mikrodalga', 'Gerilim Sensörü'],
    'Yangın Alarm': ['Panel', 'Duman Dedektörü', 'Isı Dedektörü', 'Alev Dedektörü', 'CO Dedektörü', 'Manuel Buton'],
    'Kart Okuyucu': ['RFID', 'Mifare', 'HID', 'QR', 'Pin + Kart'],
    'Biyometrik': ['Parmak İzi', 'Yüz Tanıma', 'Damar İzi'],
    'Turnike': ['Tripod', 'Full Height', 'Yarı Boy', 'Döner Kapı'],
    'Bariyer': ['Hızlı Bariyer', 'Standart Bariyer', 'Bom Bariyer'],
    'Video Kapı': ['1 Buton', '2 Buton', '4 Buton', 'Çoklu Daire'],
    'PoE Switch': ['4 Port', '8 Port', '16 Port', '24 Port'],
    'Switch': ['8 Port', '16 Port', '24 Port', '48 Port'],
  };

  // category → List<technology>
  static const Map<String, List<String>> technologies = {
    'Kamera': ['PoE', 'PoE+', 'PoE++', '12V DC', '24V AC', 'WiFi', '4G', 'Koaksiyel'],
    'Kayıt Cihazı': ['PoE NVR', 'IP NVR', 'HD-TVI', 'AHD', 'CVI', 'CVBS', 'Hibrit'],
    'Alarm': ['Kablolu', 'Kablosuz', 'Hibrit', 'IP', 'PSTN', 'GSM', 'RS-485'],
    'Geçiş Kontrol': ['Wiegand', 'OSDP', 'RS-485', 'TCP/IP', 'Offline', 'Cloud'],
    'Ağ / Network': ['Managed', 'Unmanaged', 'Gigabit', 'Fast Ethernet', 'PoE', 'PoE+', 'SFP'],
    'Ses Sistemi': ['100V Hat', '8 Ohm', 'IP Ses', 'Analog', 'Dijital'],
    'İnterkom': ['IP', 'Analog', 'SIP', '2 Telli', '4 Telli'],
    'Güç Kaynağı': ['12V DC', '24V AC', '48V DC', '220V AC', 'UPS'],
  };

  // ── Computed getter'lar ───────────────────────────────────────────────────

  String get typeLabel => typeLabels[productType] ?? productType;

  bool get isLowStock => trackInventory && stockQuantity <= reorderLevel;
  double get servicePrice => servicePriceUsd;
  double get sitePrice => sitePriceUsd;
  bool get isUsdPricing => priceCurrency.toUpperCase() == 'USD';

  /// Taksonomi hiyerarşisini "/" ile birleştirir.
  /// Örn: "Kamera / IP / Bullet / PoE"
  String get taxonomyPath {
    final parts = [
      if ((category ?? '').isNotEmpty) category!,
      if ((subCategory ?? '').isNotEmpty) subCategory!,
      if ((deviceType ?? '').isNotEmpty) deviceType!,
      if ((technology ?? '').isNotEmpty) technology!,
    ];
    return parts.join(' / ');
  }

  bool get hasTaxonomy =>
      (subCategory ?? '').isNotEmpty ||
      (deviceType ?? '').isNotEmpty ||
      (technology ?? '').isNotEmpty;

  // ── Serialization ─────────────────────────────────────────────────────────

  factory Product.fromJson(Map<String, dynamic> json) => Product(
    id: json['id'] as int,
    name: (json['name'] ?? '') as String,
    productType: (json['product_type'] ?? 'inventory') as String,
    sku: (json['sku'] ?? '') as String,
    barcode: json['barcode'] as String?,
    category: json['category'] as String?,
    subCategory: json['sub_category'] as String?,
    deviceType: json['device_type'] as String?,
    technology: json['technology'] as String?,
    brand: json['brand'] as String?,
    unit: (json['unit'] ?? 'Adet') as String,
    servicePriceUsd:
        ((json['service_price_usd'] as num?) ??
                (json['service_price'] as num?) ??
                0)
            .toDouble(),
    sitePriceUsd:
        ((json['site_price_usd'] as num?) ?? (json['site_price'] as num?) ?? 0)
            .toDouble(),
    priceCurrency: (json['price_currency'] ?? 'USD') as String,
    vatRate: ((json['vat_rate'] as num?) ?? 20).toDouble(),
    trackInventory: (json['track_inventory'] ?? true) as bool,
    stockQuantity: ((json['stock_quantity'] as num?) ?? 0).toDouble(),
    reorderLevel: ((json['reorder_level'] as num?) ?? 0).toDouble(),
    description: json['description'] as String?,
    isActive: (json['is_active'] ?? true) as bool,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'product_type': productType,
    if (sku.trim().isNotEmpty) 'sku': sku.trim(),
    if (barcode != null && barcode!.trim().isNotEmpty)
      'barcode': barcode!.trim(),
    if (category != null && category!.trim().isNotEmpty)
      'category': category!.trim(),
    if (subCategory != null && subCategory!.trim().isNotEmpty)
      'sub_category': subCategory!.trim(),
    if (deviceType != null && deviceType!.trim().isNotEmpty)
      'device_type': deviceType!.trim(),
    if (technology != null && technology!.trim().isNotEmpty)
      'technology': technology!.trim(),
    if (brand != null && brand!.trim().isNotEmpty) 'brand': brand!.trim(),
    'unit': unit,
    'service_price_usd': servicePriceUsd,
    'site_price_usd': sitePriceUsd,
    'price_currency': priceCurrency,
    'vat_rate': vatRate,
    'track_inventory': trackInventory,
    'stock_quantity': stockQuantity,
    'reorder_level': reorderLevel,
    if (description != null && description!.trim().isNotEmpty)
      'description': description!.trim(),
    'is_active': isActive,
  };
}
