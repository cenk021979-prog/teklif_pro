import '../core/api_client.dart';
import '../models/service_request.dart';
import '../models/visit.dart';

/// Servis zinciri: servis → (parça / tekrar ziyaret) takip talebi → servis.
///
/// Karar kaydı 2026-10-06: her servis kapanır; gerekiyorsa eski servise bağlı
/// yeni talep açılır ve başka teknisyene atanabilir. Müşteri kartı zinciri
/// mevcut müşteri filtreli listelerden kurar.
class ServiceChainService {
  /// Kapanmış servisten sonradan takip talebi.
  Future<ServiceRequest> createFollowUp(
    int visitId, {
    String? reason,
    String? neededParts,
    int? assignedUserId,
    DateTime? scheduledDate,
  }) async {
    final res = await ApiClient.instance.post(
      '/visits/$visitId/follow-up',
      data: followUpBody(
        reason: reason,
        neededParts: neededParts,
        assignedUserId: assignedUserId,
        scheduledDate: scheduledDate,
      ),
    );
    return ServiceRequest.fromJson(Map<String, dynamic>.from(res.data));
  }

  /// Servis formu ve sonradan açma aynı gövdeyi kullanır.
  static Map<String, dynamic> followUpBody({
    String? reason,
    String? neededParts,
    int? assignedUserId,
    DateTime? scheduledDate,
  }) => {
    if ((reason ?? '').trim().isNotEmpty) 'reason': reason!.trim(),
    if ((neededParts ?? '').trim().isNotEmpty)
      'needed_parts': neededParts!.trim(),
    'assigned_user_id': ?assignedUserId,
    if (scheduledDate != null)
      'scheduled_date': scheduledDate.toUtc().toIso8601String(),
  };

  /// Bu servisten açılmış takip talepleri.
  Future<List<ServiceRequest>> followUpsOf(int visitId) async {
    final res = await ApiClient.instance.get(
      '/service-requests/',
      queryParameters: {'follow_up_of_visit_id': visitId},
    );
    return _requests(res.data);
  }

  Future<ServiceRequest> request(int id) async {
    final res = await ApiClient.instance.get('/service-requests/$id');
    return ServiceRequest.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<ServiceVisit> visit(int id) async {
    final res = await ApiClient.instance.get('/visits/$id');
    return ServiceVisit.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<List<ServiceVisit>> visitsOf(int customerId) async {
    final res = await ApiClient.instance.get(
      '/visits/',
      queryParameters: {'customer_id': customerId},
    );
    return [
      for (final e in res.data as List)
        ServiceVisit.fromJson(Map<String, dynamic>.from(e as Map)),
    ];
  }

  Future<List<ServiceRequest>> requestsOf(int customerId) async {
    final res = await ApiClient.instance.get(
      '/service-requests/',
      queryParameters: {'customer_id': customerId},
    );
    return _requests(res.data);
  }

  static List<ServiceRequest> _requests(Object? data) => [
    for (final e in data as List)
      ServiceRequest.fromJson(Map<String, dynamic>.from(e as Map)),
  ];
}

/// Müşteri kartındaki zincir satırı: servis + ondan açılan takip talepleri +
/// (servis bir takip talebi için yapıldıysa) önceki servis.
class ServiceChainEntry {
  final ServiceVisit visit;
  final List<ServiceRequest> followUps;
  final ServiceVisit? previous;

  const ServiceChainEntry({
    required this.visit,
    required this.followUps,
    this.previous,
  });
}

/// Servisler yeniden eskiye; her servisin altında ondan açılan talepler.
List<ServiceChainEntry> buildServiceChain(
  List<ServiceVisit> visits,
  List<ServiceRequest> requests,
) {
  final byId = {for (final v in visits) v.id: v};
  final requestById = {for (final r in requests) r.id: r};
  final sorted = [...visits]
    ..sort(
      (a, b) => (b.actualDate ?? b.scheduledDate).compareTo(
        a.actualDate ?? a.scheduledDate,
      ),
    );
  return [
    for (final visit in sorted)
      ServiceChainEntry(
        visit: visit,
        followUps: [
          for (final r in requests)
            if (r.followUpOfVisitId == visit.id) r,
        ],
        previous: byId[requestById[visit.serviceRequestId]?.followUpOfVisitId],
      ),
  ];
}
