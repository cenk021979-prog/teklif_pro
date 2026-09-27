import '../core/api_client.dart';
import '../models/quote_template.dart';

class QuoteTemplateService {
  Future<List<SavedQuoteTemplate>> list() async {
    final response = await ApiClient.instance.get('/quote-templates');
    return (response.data as List)
        .map((json) => SavedQuoteTemplate.fromJson(json))
        .toList();
  }

  Future<SavedQuoteTemplate> save({
    required String title,
    required List<QuoteTemplateRow> rows,
    int? id,
  }) async {
    final data = {
      'title': title.trim(),
      'rows': rows.map((row) => row.toJson()).toList(),
    };
    final response = id == null
        ? await ApiClient.instance.post('/quote-templates', data: data)
        : await ApiClient.instance.put('/quote-templates/$id', data: data);
    return SavedQuoteTemplate.fromJson(response.data);
  }

  Future<void> delete(int id) async {
    await ApiClient.instance.delete('/quote-templates/$id');
  }

  Future<SavedQuoteTemplatePreview> preview(int id) async {
    final response = await ApiClient.instance.get(
      '/quote-templates/$id/preview',
    );
    return SavedQuoteTemplatePreview.fromJson(response.data);
  }
}
