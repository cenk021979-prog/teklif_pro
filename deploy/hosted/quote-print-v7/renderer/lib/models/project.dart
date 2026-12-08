class ProjectSection {
  final int quoteId;
  final String sectionTitle;
  final int sortOrder;
  final String quoteCode;
  final String quoteTitle;
  final String quoteStatus;
  final bool includedInTotals;
  final double totalAmountUsd;
  final double totalAmount;
  final bool hasExchangeRate;

  const ProjectSection({
    required this.quoteId,
    required this.sectionTitle,
    required this.sortOrder,
    required this.quoteCode,
    required this.quoteTitle,
    required this.quoteStatus,
    required this.includedInTotals,
    required this.totalAmountUsd,
    required this.totalAmount,
    required this.hasExchangeRate,
  });

  factory ProjectSection.fromJson(Map<String, dynamic> json) => ProjectSection(
    quoteId: json['quote_id'] as int,
    sectionTitle: json['section_title'] as String,
    sortOrder: json['sort_order'] as int,
    quoteCode: json['quote_code'] as String,
    quoteTitle: json['quote_title'] as String,
    quoteStatus: json['quote_status'] as String,
    includedInTotals: json['included_in_totals'] as bool,
    totalAmountUsd: (json['total_amount_usd'] as num).toDouble(),
    totalAmount: (json['total_amount'] as num).toDouble(),
    hasExchangeRate: json['has_exchange_rate'] as bool,
  );
}

class Project {
  final int id;
  final int customerId;
  final String customerCompanyName;
  final String title;
  final String? description;
  final String status;
  final bool isActive;
  final List<ProjectSection> sections;
  final double totalAmountUsd;
  final double totalAmount;
  final int includedQuoteCount;
  final int excludedQuoteCount;
  final int missingExchangeRateCount;
  final String totalsNote;

  static const statusLabels = {
    'draft': 'Taslak',
    'in_progress': 'Devam Ediyor',
    'completed': 'Tamamlandı',
    'cancelled': 'İptal',
  };

  const Project({
    required this.id,
    required this.customerId,
    required this.customerCompanyName,
    required this.title,
    this.description,
    required this.status,
    required this.isActive,
    required this.sections,
    required this.totalAmountUsd,
    required this.totalAmount,
    required this.includedQuoteCount,
    required this.excludedQuoteCount,
    required this.missingExchangeRateCount,
    required this.totalsNote,
  });

  String get statusLabel => statusLabels[status] ?? status;

  factory Project.fromJson(Map<String, dynamic> json) => Project(
    id: json['id'] as int,
    customerId: json['customer_id'] as int,
    customerCompanyName: json['customer_company_name'] as String,
    title: json['title'] as String,
    description: json['description'] as String?,
    status: json['status'] as String,
    isActive: json['is_active'] as bool,
    sections: (json['sections'] as List)
        .map((item) => ProjectSection.fromJson(item))
        .toList(),
    totalAmountUsd: (json['total_amount_usd'] as num).toDouble(),
    totalAmount: (json['total_amount'] as num).toDouble(),
    includedQuoteCount: json['included_quote_count'] as int,
    excludedQuoteCount: json['excluded_quote_count'] as int,
    missingExchangeRateCount: json['missing_exchange_rate_count'] as int,
    totalsNote: json['totals_note'] as String,
  );
}
