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
  final String? displayName;
  final String? modelCode;
  final String? offerDescription;
  final String? supplier;
  final List<String>? tags;
  final List<String>? matchCodes;
  final double? listPrice;
  final String? imagePath;
  final String? imageUrl;
  final String? sourceImagePath;
  final String? sourcePdf;
  final int? sourcePage;
  final String? importSource;
  final String? legacyKey;
  final bool? imageIsRepresentative;
  final String unit;
  final double servicePriceUsd;
  final double sitePriceUsd;
  final String priceCurrency;
  final double vatRate;
  final bool trackInventory;

  /// TP-021: servis sırasında kullanılan malzeme (adaptör, RJ45, HDD…).
  final bool isServiceMaterial;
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
    this.displayName,
    this.modelCode,
    this.offerDescription,
    this.supplier,
    this.tags,
    this.matchCodes,
    this.listPrice,
    this.imagePath,
    this.imageUrl,
    this.sourceImagePath,
    this.sourcePdf,
    this.sourcePage,
    this.importSource,
    this.legacyKey,
    this.imageIsRepresentative,
    required this.unit,
    required this.servicePriceUsd,
    required this.sitePriceUsd,
    required this.priceCurrency,
    required this.vatRate,
    required this.trackInventory,
    this.isServiceMaterial = false,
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
    'Geçiş Kontrol': [
      'Kart Okuyucu',
      'Biyometrik',
      'Turnike',
      'Bariyer',
      'Kapı Kontrol',
    ],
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
    'Merkezi Alarm': [
      'Panel',
      'Dedektör PIR',
      'Dedektör MW',
      'Dedektör Çift',
      'Siren',
      'Klavye',
    ],
    'Perimeter': ['Aktif Kızılötesi', 'Mikrodalga', 'Gerilim Sensörü'],
    'Yangın Alarm': [
      'Panel',
      'Duman Dedektörü',
      'Isı Dedektörü',
      'Alev Dedektörü',
      'CO Dedektörü',
      'Manuel Buton',
    ],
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
    'Kamera': [
      'PoE',
      'PoE+',
      'PoE++',
      '12V DC',
      '24V AC',
      'WiFi',
      '4G',
      'Koaksiyel',
    ],
    'Kayıt Cihazı': [
      'PoE NVR',
      'IP NVR',
      'HD-TVI',
      'AHD',
      'CVI',
      'CVBS',
      'Hibrit',
    ],
    'Alarm': ['Kablolu', 'Kablosuz', 'Hibrit', 'IP', 'PSTN', 'GSM', 'RS-485'],
    'Geçiş Kontrol': [
      'Wiegand',
      'OSDP',
      'RS-485',
      'TCP/IP',
      'Offline',
      'Cloud',
    ],
    'Ağ / Network': [
      'Managed',
      'Unmanaged',
      'Gigabit',
      'Fast Ethernet',
      'PoE',
      'PoE+',
      'SFP',
    ],
    'Ses Sistemi': ['100V Hat', '8 Ohm', 'IP Ses', 'Analog', 'Dijital'],
    'İnterkom': ['IP', 'Analog', 'SIP', '2 Telli', '4 Telli'],
    'Güç Kaynağı': ['12V DC', '24V AC', '48V DC', '220V AC', 'UPS'],
  };

  // ── Computed getter'lar ───────────────────────────────────────────────────

  String get typeLabel => typeLabels[productType] ?? productType;

  static final RegExp _hikvisionModelRegex = RegExp(
    r'\b(i?DS-[A-Za-z0-9]+(?:-[A-Za-z0-9/_-]+)*)\b',
    caseSensitive: false,
  );

  static String normalizeHikvisionModelSlug(String slug) {
    var s = slug.trim();
    if (s.toLowerCase().startsWith('ids-')) {
      s = 'iDS-${s.substring(4).toUpperCase()}';
    } else if (s.toLowerCase().startsWith('ds-')) {
      s = 'DS-${s.substring(3).toUpperCase()}';
    } else {
      s = s.toUpperCase();
    }
    s = s.replaceAllMapped(
      RegExp(r'-(M\d+)-S$', caseSensitive: false),
      (m) => '-${m.group(1)}/S',
    );
    s = s.replaceAllMapped(
      RegExp(r'-(\d+P)$', caseSensitive: false),
      (m) => '/${m.group(1)}',
    );
    return s;
  }

  /// UI, teklif ve PDF çıktılarında kullanıcıya gösterilecek ürün/model kodu.
  /// Dahili katalog/import kodlarını (`v075|...`, `imported`) gizler,
  /// Hikvision veya model kodlu ürünlerde gerçek modeli,
  /// normal ürünlerde ise kısa SKU'yu döndürür.
  String get presentationCode {
    if ((modelCode ?? '').trim().isNotEmpty) {
      final mc = modelCode!.trim();
      if (!mc.contains('|') &&
          !mc.startsWith('v07') &&
          mc.toLowerCase() != 'imported') {
        return mc;
      }
    }

    final cleanSku = sku.trim();
    final isInternalSku = _isInternalSku(cleanSku);

    // 1. Hikvision veya benzeri gerçek model kalıbı name içinde aranır
    final nameMatch = _hikvisionModelRegex.firstMatch(name);
    if (nameMatch != null) {
      final code = nameMatch.group(1);
      if (code != null && code.isNotEmpty) {
        return code;
      }
    }

    // 2. displayName içinde aranır
    if (displayName != null) {
      final displayMatch = _hikvisionModelRegex.firstMatch(displayName!);
      if (displayMatch != null) {
        final code = displayMatch.group(1);
        if (code != null && code.isNotEmpty) {
          return code;
        }
      }
    }

    // 3. Normal / temiz SKU ise aynen döndür
    if (!isInternalSku && cleanSku.isNotEmpty) {
      return cleanSku;
    }

    // 4. Dahili boru SKU'su ise temiz parça çıkar ve slug normalizasyonu uygula
    final extractedFromSku = _extractCleanTokenFromPipeString(cleanSku);
    if (extractedFromSku != null) {
      return extractedFromSku;
    }

    // 5. Fallback: Temiz SKU varsa döndür, aksi halde boş string (asla v075|... döndürme)
    if (!isInternalSku && cleanSku.isNotEmpty) {
      return cleanSku;
    }
    return '';
  }

  /// Import/seed tarafından üretilen dahili SKU (`seed|...|hash`, `v075|...`).
  /// Eşleştirme için DB'de kalır, kullanıcıya gösterilmez ve düzenlenmez.
  static bool _isInternalSku(String value) {
    final s = value.trim().toLowerCase();
    return s.contains('|') || s.startsWith('v07') || s.contains('imported');
  }

  bool get hasInternalSku => _isInternalSku(sku);

  /// Kullanıcıya gösterilebilecek temiz SKU; dahili anahtarlarda boş döner.
  String get displaySku => hasInternalSku ? '' : sku.trim();

  static bool _isInternalToken(String value) {
    final lower = value.trim().toLowerCase();
    if (lower.isEmpty) return true;
    return lower.contains('|') ||
        lower.startsWith('v07') ||
        lower == 'imported' ||
        lower.contains('imported') ||
        RegExp(r'^[a-f0-9]{10,}$').hasMatch(lower);
  }

  static String? _extractCleanTokenFromPipeString(String raw) {
    if (!raw.contains('|')) return null;
    final parts = raw.split('|');
    final source = parts.first.trim().toLowerCase();
    if (source == 'seed' || source.startsWith('v07')) {
      if (parts.length < 3) return null;
      final modelToken = parts[2].trim();
      if (modelToken.isEmpty ||
          RegExp(r'^[a-f0-9]{6,}$', caseSensitive: false)
              .hasMatch(modelToken)) {
        return null;
      }
      return normalizeHikvisionModelSlug(modelToken);
    }
    for (final part in parts) {
      final token = part.trim();
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      if (lower.startsWith('v07') ||
          lower == 'seed' ||
          lower == 'imported' ||
          lower == 'hikvision' ||
          lower.length >= 32 ||
          RegExp(r'^[a-f0-9]{6,}$').hasMatch(lower)) {
        continue;
      }
      return normalizeHikvisionModelSlug(token);
    }
    return null;
  }

  String get catalogName {
    final candidate = (displayName ?? '').trim().isNotEmpty
        ? displayName!.trim()
        : name.trim();
    if (!_isInternalToken(candidate)) {
      return candidate;
    }
    final fallbackDesc = (offerDescription ?? description ?? '')
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !_isInternalToken(line))
        .firstOrNull;
    if (fallbackDesc != null && fallbackDesc.isNotEmpty) {
      return fallbackDesc;
    }
    final extracted = _extractCleanTokenFromPipeString(candidate) ??
        _extractCleanTokenFromPipeString(name.trim()) ??
        _extractCleanTokenFromPipeString(sku.trim());
    if (extracted != null && extracted.isNotEmpty) {
      return extracted;
    }
    return 'Ürün #$id';
  }

  bool get hasValidImage {
    for (final raw in [imageUrl, imagePath, sourceImagePath]) {
      final trimmed = (raw ?? '').trim();
      if (trimmed.isNotEmpty && trimmed.toLowerCase() != 'null') {
        return true;
      }
    }
    return false;
  }

  /// Kullanıcıya gösterilecek temiz marka. Dahili/yer tutucu değerler boş döner.
  String get presentationBrand {
    final cleanBrand = (brand ?? '').trim();
    if (cleanBrand.isEmpty ||
        _isInternalToken(cleanBrand) ||
        cleanBrand.toLowerCase() == 'model seçilecek') {
      return '';
    }
    return cleanBrand;
  }

  /// Marka · Model · Kısa ad üçlüsünün tek kaynağı. Katalog satırı, ürün
  /// seçicileri ve detay ekranı aynı çekirdeği kullanır; dahili SKU/hash asla
  /// buradan geçmez.
  ({String brand, String code, String title}) get _identity {
    final cleanBrand = presentationBrand;
    final code = presentationCode.trim();
    final title = catalogName.trim();
    final brandLower = cleanBrand.toLowerCase();
    return (
      brand:
          cleanBrand.isNotEmpty &&
              !code.toLowerCase().startsWith(brandLower) &&
              !title.toLowerCase().startsWith(brandLower)
          ? cleanBrand
          : '',
      code: code.isNotEmpty && !_isInternalToken(code) ? code : '',
      title:
          title.isNotEmpty &&
              !_isInternalToken(title) &&
              _normalizeLineKey(title) != _normalizeLineKey(code)
          ? title
          : '',
    );
  }

  /// Katalog satırı ana başlığı: "Marka · Model". Model yoksa kısa ürün adı,
  /// o da yoksa "Ürün #id".
  String get catalogHeadline {
    final identity = _identity;
    final head = [identity.brand, identity.code].where((p) => p.isNotEmpty);
    if (head.isNotEmpty) return head.join(' · ');
    return identity.title.isNotEmpty ? identity.title : 'Ürün #$id';
  }

  /// Başlığın altındaki kısa ürün adı. Başlıkta zaten kullanılmışsa boştur.
  String get catalogSubtitle {
    final identity = _identity;
    return identity.brand.isEmpty && identity.code.isEmpty ? '' : identity.title;
  }

  /// Internal SKU/slug/hash dizilerini asla göstermeyen kullanıcı dostu seçim etiketi.
  /// Öncelik: Marka · Model · kısa ürün adı.
  String get selectionLabel {
    final identity = _identity;
    final parts = [
      identity.brand,
      identity.code,
      identity.title,
    ].where((p) => p.isNotEmpty);
    return parts.isEmpty ? 'Ürün #$id' : parts.join(' · ');
  }

  /// Servis formu ve müşteri belgesi için kısa ad: "Marka Kısa Ad"
  /// (ör. "Hikvision PoE Switch 4+2"). Kısa ad yoksa temiz model kodu.
  /// Dahili SKU/hash asla buradan geçmez.
  String get shortLabel {
    final identity = _identity;
    final main = identity.title.isNotEmpty ? identity.title : identity.code;
    final parts = [identity.brand, main].where((p) => p.isNotEmpty);
    return parts.isEmpty ? 'Ürün #$id' : parts.join(' ');
  }

  /// Kayıtlı bir kod metninden kullanıcıya gösterilebilecek model kodu;
  /// dahili anahtar (`v075|…`, hash) ise boş döner.
  static String cleanCode(String? raw) {
    final code = (raw ?? '').trim();
    if (code.isEmpty) return '';
    final extracted = _extractCleanTokenFromPipeString(code);
    if (extracted != null) return extracted;
    return _isInternalToken(code) ? '' : code;
  }

  /// Kayıtlı bir malzeme adından dahili satırları atar. Hepsi dahiliyse
  /// kod içindeki temiz model token'ına, o da yoksa boşa düşer.
  static String cleanMaterialName(String? name, [String? code]) {
    final cleaned = deduplicateLines([name]);
    return cleaned.isNotEmpty ? cleaned : cleanCode(code);
  }

  /// Teklif/kalem açıklaması için tekrarlayan ürün başlığı/açıklama satırlarını tekilleştirir.
  String get quoteDescription =>
      deduplicateLines([displayName ?? name, offerDescription]);

  static String _normalizeLineKey(String input) {
    return input
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
  }

  /// Birden fazla metin kaynağını satır bazında normalize ederek tekrarları kaldırır.
  static String deduplicateLines(Iterable<String?> sources) {
    final seen = <String>{};
    final result = <String>[];
    for (final source in sources) {
      if (source == null) continue;
      for (final rawLine in source.split(RegExp(r'\r?\n'))) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;
        if (_isInternalToken(line)) {
          continue;
        }
        final key = _normalizeLineKey(line);
        if (key.isEmpty || seen.contains(key)) continue;
        seen.add(key);
        result.add(line);
      }
    }
    return result.join('\n');
  }

  bool get hasRepresentativeImage =>
      imageIsRepresentative == true ||
      [
        description ?? '',
        offerDescription ?? '',
        ...?tags,
      ].join(' ').toLowerCase().contains('temsili');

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
    displayName: json['display_name'] as String?,
    modelCode: json['model_code'] as String?,
    offerDescription: json['offer_description'] as String?,
    supplier: json['supplier'] as String?,
    tags: (json['tags'] as List?)?.map((value) => value.toString()).toList(),
    matchCodes: (json['match_codes'] as List?)
        ?.map((value) => value.toString())
        .toList(),
    listPrice: (json['list_price'] as num?)?.toDouble(),
    imagePath:
        (json['image_path'] ?? json['source_image_path'] ?? json['image_url'])
            as String?,
    imageUrl: json['image_url'] as String?,
    sourceImagePath: json['source_image_path'] as String?,
    sourcePdf: json['source_pdf'] as String?,
    sourcePage: json['source_page'] as int?,
    importSource: json['import_source'] as String?,
    legacyKey: json['legacy_key'] as String?,
    imageIsRepresentative: json['image_is_representative'] as bool?,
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
    isServiceMaterial: (json['is_service_material'] ?? false) as bool,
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
    if (displayName != null) 'display_name': displayName,
    if (modelCode != null) 'model_code': modelCode,
    if (offerDescription != null) 'offer_description': offerDescription,
    if (supplier != null) 'supplier': supplier,
    if (tags != null) 'tags': tags,
    if (matchCodes != null) 'match_codes': matchCodes,
    if (listPrice != null) 'list_price': listPrice,
    if (imageUrl != null) 'image_url': imageUrl,
    if (sourceImagePath != null || imagePath != null)
      'source_image_path': sourceImagePath ?? imagePath,
    if (sourcePdf != null) 'source_pdf': sourcePdf,
    if (sourcePage != null) 'source_page': sourcePage,
    if (importSource != null) 'import_source': importSource,
    if (legacyKey != null) 'legacy_key': legacyKey,
    'unit': unit,
    'service_price_usd': servicePriceUsd,
    'site_price_usd': sitePriceUsd,
    'price_currency': priceCurrency,
    'vat_rate': vatRate,
    'track_inventory': trackInventory,
    'is_service_material': isServiceMaterial,
    'stock_quantity': stockQuantity,
    'reorder_level': reorderLevel,
    if (description != null && description!.trim().isNotEmpty)
      'description': description!.trim(),
    'is_active': isActive,
  };
}
