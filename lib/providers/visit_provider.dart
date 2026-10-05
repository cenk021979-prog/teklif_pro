import 'package:flutter/material.dart';

import '../core/api_exception.dart';
import '../core/app_notifications.dart';
import '../models/visit.dart';
import '../services/visit_service.dart';

class VisitProvider extends ChangeNotifier {
  final _service = VisitService();
  List<ServiceVisit> _items = [];
  bool _loading = false;
  String? _error;
  ServiceVisit? _lastSaved;

  List<ServiceVisit> get items => _items;

  /// Son create/update sonucu; form kayıttan sonra detaya buradan gider.
  ServiceVisit? get lastSaved => _lastSaved;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _items = await _service.list();
    } catch (e) {
      _error = parseApiError(e);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> create(Map<String, dynamic> data) async {
    final v = await _service.create(data);
    _lastSaved = v;
    _items.insert(0, v);
    notifyListeners();
    await _notifySafely(
      title: 'Yeni servis formu hazırlandı',
      body:
          '${v.customerCompanyName ?? 'Müşteri'} için ${v.serviceCode ?? 'servis formu'} oluşturuldu.',
    );
  }

  /// Kayıt sunucuda tamamlandıktan sonra bildirim hatası kaydı başarısız
  /// göstermemeli; aksi halde kullanıcı tekrar kaydedip mükerrer servis açar.
  Future<void> _notifySafely({required String title, required String body}) async {
    try {
      await AppNotifications.instance.notify(
        AppNotificationTopic.serviceForms,
        title: title,
        body: body,
      );
    } catch (error) {
      debugPrint('Servis bildirimi gösterilemedi: $error');
    }
  }

  Future<void> update(int id, Map<String, dynamic> data) async {
    final previous = _items.where((e) => e.id == id).firstOrNull;
    final v = await _service.update(id, data);
    _lastSaved = v;
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx != -1) _items[idx] = v;
    notifyListeners();
    await _notifySafely(
      title: previous?.status != v.status
          ? 'Servis formu durumu güncellendi'
          : 'Servis formu güncellendi',
      body: previous?.status != v.status
          ? '${v.serviceCode ?? 'Servis formu'} durumu ${v.statusLabel} oldu.'
          : '${v.serviceCode ?? 'Servis formu'} kaydı güncellendi.',
    );
  }

  Future<void> delete(int id) async {
    await _service.delete(id);
    _items.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  Future<void> sendEmail(
    int id, {
    required String email,
    String? subject,
    String? message,
  }) async {
    await _service.sendEmail(
      id,
      email: email,
      subject: subject,
      message: message,
    );
    final visit = _items.where((e) => e.id == id).firstOrNull;
    await AppNotifications.instance.notify(
      AppNotificationTopic.serviceForms,
      title: 'Servis formu mail ile gönderildi',
      body:
          '${visit?.serviceCode ?? 'Servis formu'} belgesi $email adresine gönderildi.',
    );
  }
}
