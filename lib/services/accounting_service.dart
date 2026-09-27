import '../core/api_client.dart';

class AccountingService {
  Future<List<Map<String, dynamic>>> list(
    String resource, {
    Map<String, dynamic>? query,
  }) async {
    final response = await ApiClient.instance.get(
      '/accounting/$resource',
      queryParameters: query,
    );
    return (response.data as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> approve(int visitId, Map<String, dynamic> data) async {
    await ApiClient.instance.post(
      '/accounting/services/$visitId/approve',
      data: data,
    );
  }

  Future<void> payment(Map<String, dynamic> data) async {
    await ApiClient.instance.post('/accounting/payments', data: data);
  }

  Future<void> saveIncoming(Map<String, dynamic> data, {int? id}) async {
    if (id == null) {
      await ApiClient.instance.post(
        '/accounting/incoming-invoices',
        data: data,
      );
    } else {
      await ApiClient.instance.put(
        '/accounting/incoming-invoices/$id',
        data: data,
      );
    }
  }

  Future<void> deleteIncoming(int id) async {
    await ApiClient.instance.delete('/accounting/incoming-invoices/$id');
  }
}
