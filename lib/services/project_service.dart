import '../core/api_client.dart';
import '../models/project.dart';
import '../models/project_document.dart';

class ProjectService {
  Future<ProjectDocument> document(int id) async => ProjectDocument.fromJson(
    (await ApiClient.instance.get('/projects/$id/document')).data,
  );
  Future<List<Project>> list({bool includeInactive = false}) async {
    final response = await ApiClient.instance.get(
      '/projects/',
      queryParameters: {'include_inactive': includeInactive},
    );
    return (response.data as List)
        .map((item) => Project.fromJson(item))
        .toList();
  }

  Future<Project> get(int id) async => Project.fromJson(
    (await ApiClient.instance.get(
      '/projects/$id',
      queryParameters: {'include_inactive': true},
    )).data,
  );

  Future<Project> create(Map<String, dynamic> data) async => Project.fromJson(
    (await ApiClient.instance.post('/projects/', data: data)).data,
  );

  Future<Project> update(int id, Map<String, dynamic> data) async =>
      Project.fromJson(
        (await ApiClient.instance.put('/projects/$id', data: data)).data,
      );

  Future<void> archive(int id) async =>
      ApiClient.instance.delete('/projects/$id');

  Future<Project> attach(int id, int quoteId, String title) async =>
      Project.fromJson(
        (await ApiClient.instance.post(
          '/projects/$id/quotes',
          data: {'quote_id': quoteId, 'section_title': title},
        )).data,
      );

  Future<Project> detach(int id, int quoteId) async => Project.fromJson(
    (await ApiClient.instance.delete('/projects/$id/quotes/$quoteId')).data,
  );

  Future<Project> rename(int id, int quoteId, String title) async =>
      Project.fromJson(
        (await ApiClient.instance.put(
          '/projects/$id/quotes/$quoteId',
          data: {'section_title': title},
        )).data,
      );

  Future<Project> reorder(int id, List<int> quoteIds) async => Project.fromJson(
    (await ApiClient.instance.put(
      '/projects/$id/quotes/order',
      data: {'quote_ids': quoteIds},
    )).data,
  );
}
