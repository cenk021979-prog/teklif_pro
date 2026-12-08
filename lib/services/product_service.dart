import '../core/api_client.dart';
import '../models/product.dart';

class ProductService {
  final bool includeInactive;

  ProductService({this.includeInactive = false});

  Future<List<Product>> list({String? search}) async {
    final query = search?.trim();
    final res = await ApiClient.instance.get(
      '/products/',
      queryParameters: {
        if (query != null && query.isNotEmpty) 'search': query,
        if (includeInactive) 'include_inactive': true,
      },
    );
    return (res.data as List).map((e) => Product.fromJson(e)).toList();
  }

  Future<Product> create(Map<String, dynamic> data) async {
    final res = await ApiClient.instance.post('/products/', data: data);
    return Product.fromJson(res.data);
  }

  Future<Product> update(int id, Map<String, dynamic> data) async {
    final res = await ApiClient.instance.put('/products/$id', data: data);
    return Product.fromJson(res.data);
  }

  Future<void> delete(int id) async {
    await ApiClient.instance.delete('/products/$id');
  }

  Future<Map<String, dynamic>> importPreview({
    String? fileBytesBase64,
    String? filename,
    List<List<String>>? rows,
  }) async {
    final res = await ApiClient.instance.post(
      '/products/import-preview',
      data: {
        'file_bytes_base64': ?fileBytesBase64,
        'filename': ?filename,
        'rows': ?rows,
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> importApply({
    required List<Map<String, dynamic>> items,
  }) async {
    final res = await ApiClient.instance.post(
      '/products/import-apply',
      data: {'items': items},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }
}
