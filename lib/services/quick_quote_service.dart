import '../core/api_client.dart';
import '../models/quick_quote.dart';

class QuickQuoteService {
  Future<List<QuickQuoteTemplate>> templates() async {
    final response = await ApiClient.instance.get('/quick-quotes/templates');
    return (response.data as List)
        .map(
          (json) =>
              QuickQuoteTemplate.fromJson(Map<String, dynamic>.from(json as Map)),
        )
        .toList();
  }

  Future<QuickQuotePreview> preview(Map<String, dynamic> input) async {
    final response = await ApiClient.instance.post(
      '/quick-quotes/preview',
      data: input,
    );
    return QuickQuotePreview.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }
}
