class ServiceRequest {
  final int id;
  final int customerId;
  final String title;
  final String? description;
  final String status;
  final String priority;
  final String? location;
  final DateTime? scheduledDate;
  final DateTime createdAt;

  /// Takip zinciri: bu talep hangi servisten açıldı (parça / tekrar ziyaret).
  final int? followUpOfVisitId;
  final String? neededParts;
  final int? assignedUserId;

  ServiceRequest({
    required this.id,
    required this.customerId,
    required this.title,
    this.description,
    required this.status,
    required this.priority,
    this.location,
    this.scheduledDate,
    required this.createdAt,
    this.followUpOfVisitId,
    this.neededParts,
    this.assignedUserId,
  });

  bool get isFollowUp => followUpOfVisitId != null;

  factory ServiceRequest.fromJson(Map<String, dynamic> json) => ServiceRequest(
    id: json['id'],
    customerId: json['customer_id'],
    title: json['title'],
    description: json['description'],
    status: json['status'],
    priority: json['priority'] ?? 'normal',
    location: json['location'],
    scheduledDate: json['scheduled_date'] != null
        ? DateTime.parse(json['scheduled_date'])
        : null,
    createdAt: DateTime.parse(json['created_at']),
    followUpOfVisitId: json['follow_up_of_visit_id'] as int?,
    neededParts: json['needed_parts'] as String?,
    assignedUserId: json['assigned_user_id'] as int?,
  );

  static const Map<String, String> statusLabels = {
    'new': 'Yeni',
    'quoted': 'Teklif Verildi',
    'in_progress': 'Devam Ediyor',
    'completed': 'Tamamlandı',
    'cancelled': 'İptal',
  };

  String get statusLabel => statusLabels[status] ?? status;
}
