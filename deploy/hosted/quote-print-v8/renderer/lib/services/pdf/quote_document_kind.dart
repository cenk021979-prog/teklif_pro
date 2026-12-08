enum QuoteDocumentKind {
  offer,
  proforma;

  String get label => this == proforma ? 'Proforma' : 'Teklif';
  String get heading => this == proforma ? 'PROFORMA' : 'TEKLİF';
  String get filePrefix => this == proforma ? 'Proforma' : 'Teklif';
}
