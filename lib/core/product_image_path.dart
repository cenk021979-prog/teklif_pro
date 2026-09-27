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
