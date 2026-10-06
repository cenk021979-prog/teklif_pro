import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/api_client.dart';

/// Sunucuda kayıtlı servis fotoğrafı (dosya arşivde, burada metadata).
class ServicePhoto {
  final int id;
  final int visitId;
  final String clientUid;
  final String storedPath;
  final String contentType;
  final int sizeBytes;
  final String? caption;

  /// "camera" = uygulamada çekildi, "gallery" = galeriden eklendi.
  final String? source;

  const ServicePhoto({
    required this.id,
    required this.visitId,
    required this.clientUid,
    required this.storedPath,
    required this.contentType,
    required this.sizeBytes,
    this.caption,
    this.source,
  });

  factory ServicePhoto.fromJson(Map<String, dynamic> json) => ServicePhoto(
    id: json['id'] as int,
    visitId: json['visit_id'] as int,
    clientUid: json['client_uid'] as String,
    storedPath: json['stored_path'] as String,
    contentType: json['content_type'] as String,
    sizeBytes: json['size_bytes'] as int,
    caption: json['caption'] as String?,
    source: json['source'] as String?,
  );

  String get fileName => storedPath.split('/').last;

  static String? sourceLabel(String? source) => switch (source) {
    'camera' => 'Uygulamada çekildi',
    'gallery' => 'Galeriden eklendi',
    _ => null,
  };
}

/// TP-022: servis fotoğrafı yükleme/listeleme. Her yükleme istemcinin ürettiği
/// kimlikle gider; bağlantı kopup tekrar gönderilirse mükerrer kayıt oluşmaz.
class ServicePhotoService {
  static final _random = Random.secure();

  static String newClientUid() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<List<ServicePhoto>> list(int visitId) async {
    final res = await ApiClient.instance.get('/visits/$visitId/photos');
    return (res.data as List)
        .map((e) => ServicePhoto.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<ServicePhoto> upload(
    int visitId, {
    required String clientUid,
    required Uint8List bytes,
    String? fileName,
    String? caption,
    String? source,
  }) async {
    final res = await ApiClient.instance.post(
      '/visits/$visitId/photos',
      data: {
        'client_uid': clientUid,
        'file_name': fileName,
        if ((caption ?? '').trim().isNotEmpty) 'caption': caption!.trim(),
        'data_base64': base64Encode(bytes),
        'source': ?source,
      },
    );
    return ServicePhoto.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<ServicePhoto> updateCaption(
    int visitId,
    int photoId,
    String? caption,
  ) async {
    final res = await ApiClient.instance.patch(
      '/visits/$visitId/photos/$photoId',
      data: {'caption': caption},
    );
    return ServicePhoto.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<void> remove(int visitId, int photoId) async {
    await ApiClient.instance.delete('/visits/$visitId/photos/$photoId');
  }

  /// Oturum başlığıyla indirilir (Image.network başlık taşımaz).
  Future<Uint8List> content(int visitId, int photoId) async {
    final res = await ApiClient.instance.get<List<int>>(
      '/visits/$visitId/photos/$photoId/content',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(res.data ?? const []);
  }
}
