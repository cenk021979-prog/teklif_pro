import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import 'local_product_image_store.dart';
import 'product_image_path.dart';
import 'selected_file.dart';

ProductImageStore createProductImageStore() => IoProductImageStore();

/// Görselleri `%LOCALAPPDATA%\TeklifPro\product_images` altına kopyalar.
/// [directory] yalnız testler içindir.
class IoProductImageStore extends ProductImageStore {
  final Directory? directory;

  IoProductImageStore({this.directory});

  @override
  bool get supported => Platform.isWindows;

  Directory get _dir {
    if (directory != null) return directory!;
    final env = Platform.environment;
    final base =
        env['LOCALAPPDATA'] ??
        env['APPDATA'] ??
        env['HOME'] ??
        env['USERPROFILE'];
    if (base == null || base.isEmpty) {
      return Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}TeklifPro'
        '${Platform.pathSeparator}product_images',
      );
    }
    return Directory(
      '$base${Platform.pathSeparator}TeklifPro'
      '${Platform.pathSeparator}product_images',
    );
  }

  @override
  Future<SelectedFile?> pickImage() async {
    if (!Platform.isWindows) return null;
    try {
      const script =
          "[System.Reflection.Assembly]::LoadWithPartialName('System.Windows.Forms') | Out-Null; "
          "\$dlg = New-Object System.Windows.Forms.OpenFileDialog; "
          "\$dlg.Filter = 'Gorsel Dosyalari (*.png;*.jpg;*.jpeg;*.webp)|*.png;*.jpg;*.jpeg;*.webp'; "
          "\$dlg.Title = 'Urun Gorseli Sec'; "
          "if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { "
          "  Write-Output \$dlg.FileName "
          "}";
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        script,
      ]);
      final out = (res.stdout as String).trim();
      if (out.isEmpty) return null;
      final file = File(out);
      if (!await file.exists()) return null;
      if (await file.length() > ProductImageStore.maxBytes) {
        throw const ProductImageException('Görsel en fazla 5 MB olabilir.');
      }
      final name = file.uri.pathSegments.isNotEmpty
          ? file.uri.pathSegments.last
          : 'gorsel';
      return SelectedFile(
        name: name,
        bytes: await file.readAsBytes(),
        path: file.path,
      );
    } on ProductImageException {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> saveBytes(String originalName, Uint8List bytes) async {
    final extension = validatedImageExtension(originalName, bytes);
    final dir = _dir;
    await dir.create(recursive: true);
    final fileName = generateLocalImageFileName(extension);
    await File(
      '${dir.path}${Platform.pathSeparator}$fileName',
    ).writeAsBytes(bytes, flush: true);
    return productLocalImageRef(fileName);
  }

  @override
  ImageProvider? providerFor(String? ref) {
    final name = productLocalImageName(ref);
    if (name == null) return null;
    final file = File('${_dir.path}${Platform.pathSeparator}$name');
    return file.existsSync() ? FileImage(file) : null;
  }
}
