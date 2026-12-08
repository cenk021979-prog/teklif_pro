class Branding {
  static const companyName = 'Güde Teknoloji';
  static const companyTagline = 'Güvenlik ve Bina Teknolojileri';
  static const logoAsset = 'assets/branding/gude_logo.png';

  /// Yeni yatay Güde Teknoloji logosu (beyaz zeminli JPG, ~1,52:1).
  /// Yalnız geniş ve beyaz alanlarda kullanılır; kare ikon/menü alanları
  /// şeffaf sembol kaynak gelene kadar [logoAsset] ile kalır.
  static const logoWideAsset = 'assets/branding/gude_logo_wide.jpg';
  static const logoWideAspect = 2048 / 1351;
  static const website = 'www.gudeteknoloji.com.tr';
  static const companyPhoneDisplay = '0 543 795 60 44';
  static const companyPhoneRaw = '+905437956044';
  static const companyAddress =
      'Yalı Mah. 6436 Sok. No: 37/A, Karşıyaka, İzmir';
  static const companyDistrict = 'Karşıyaka / İzmir';

  static final String googleMapsQuery = Uri.encodeComponent(companyAddress);
  static final String googleMapsUrl =
      'https://www.google.com/maps/search/?api=1&query=$googleMapsQuery';
  static final String googleMapsEmbedUrl =
      'https://www.google.com/maps?q=$googleMapsQuery&z=16&output=embed';
}
