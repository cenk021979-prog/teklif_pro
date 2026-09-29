/// Kullanıcının forma eklediği görseller DB'de `local:<dosya>` referansı olarak
/// (`image_url` alanında) tutulur; `source_image_path` katalog orijinali kalır.
const productLocalImagePrefix = 'local:';

final RegExp _localImageName = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._-]{0,120}\.(?:png|jpg|jpeg|webp)$',
  caseSensitive: false,
);

/// `local:<dosya>` referansını yalnız güvenli bir dosya adına çevirir.
/// Klasör, `..`, şema veya sürücü içeren değerler reddedilir.
String? productLocalImageName(String? source) {
  final value = source?.trim();
  if (value == null || !value.startsWith(productLocalImagePrefix)) return null;
  final name = value.substring(productLocalImagePrefix.length);
  if (name.contains('..') || !_localImageName.hasMatch(name)) return null;
  return name;
}

String productLocalImageRef(String fileName) =>
    '$productLocalImagePrefix$fileName';

/// Maps catalog paths to bundled images without loading arbitrary local/network files.
String? productImageAssetPath(String? source) {
  if (source == null || source.trim().isEmpty) return null;
  var path = source.trim().replaceAll('\\', '/');
  if (path.contains(RegExp(r'[%?#\x00]')) ||
      path.split('/').contains('..') ||
      (Uri.tryParse(path)?.hasScheme == true &&
          !RegExp(r'^[A-Za-z]:/').hasMatch(path))) {
    return null;
  }
  final assetStart = path.toLowerCase().indexOf('assets/');
  if (assetStart >= 0) {
    path = path.substring(assetStart);
  } else {
    if (path.startsWith('./')) path = path.substring(2);
    path = 'assets/$path';
  }
  if (!RegExp(
    r'^assets/product_images(?:_v073|_v075)?/[^/]+\.(?:png|jpg|jpeg|webp)$',
    caseSensitive: false,
  ).hasMatch(path)) {
    return null;
  }
  return path;
}
