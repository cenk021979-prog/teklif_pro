import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';

import '../core/api_client.dart';

/// Makine okumasının alan işareti: `missing` (bulunamadı) veya `uncertain`
/// (tahmin; kontrol edilmeli).
class DraftFlag {
  final String level;
  final String reason;

  const DraftFlag({required this.level, required this.reason});

  bool get isMissing => level == 'missing';

  /// TP-025: önceki onaydan gelen öneri; yine kullanıcı onayı gerekir.
  bool get isSuggested => level == 'suggested';

  /// Turuncu: tahmin, kırmızı: eksik, mavi: öneri.
  Color get color => isMissing
      ? const Color(0xFFC62828)
      : isSuggested
      ? const Color(0xFF1565C0)
      : const Color(0xFFE65100);

  factory DraftFlag.fromJson(Map<String, dynamic> json) => DraftFlag(
    level: json['level'] as String? ?? 'uncertain',
    reason: json['reason'] as String? ?? '',
  );
}

/// TP-023 belge taslağı. Alanlar sunucudaki gibi metin/ondalık metin tutulur
/// (kuruş kaybı olmasın); düzenleme ekranı kendi denetleyicilerini kullanır.
class DocumentDraft {
  final int id;
  final String? originalName;
  final String contentType;
  final int sizeBytes;
  final String sourceKind;
  final int? pageCount;
  final String status;
  final String? extractedText;
  final Map<String, dynamic> fields;
  final Map<String, dynamic> extractedFields;
  final Map<String, DraftFlag> flags;
  final int? incomingInvoiceId;
  final DateTime createdAt;

  const DocumentDraft({
    required this.id,
    required this.originalName,
    required this.contentType,
    required this.sizeBytes,
    required this.sourceKind,
    required this.pageCount,
    required this.status,
    required this.extractedText,
    required this.fields,
    required this.extractedFields,
    required this.flags,
    this.incomingInvoiceId,
    required this.createdAt,
  });

  factory DocumentDraft.fromJson(Map<String, dynamic> json) => DocumentDraft(
    id: json['id'] as int,
    originalName: json['original_name'] as String?,
    contentType: json['content_type'] as String,
    sizeBytes: json['size_bytes'] as int? ?? 0,
    sourceKind: json['source_kind'] as String,
    pageCount: json['page_count'] as int?,
    status: json['status'] as String,
    extractedText: json['extracted_text'] as String?,
    fields: Map<String, dynamic>.from(json['fields'] as Map? ?? const {}),
    extractedFields: Map<String, dynamic>.from(
      json['extracted_fields'] as Map? ?? const {},
    ),
    flags: {
      for (final entry in Map<String, dynamic>.from(
        json['flags'] as Map? ?? const {},
      ).entries)
        entry.key: DraftFlag.fromJson(Map<String, dynamic>.from(entry.value)),
    },
    incomingInvoiceId: json['incoming_invoice_id'] as int?,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  bool get isEditable => status == 'draft';
  bool get isImage => contentType.startsWith('image/');
  bool get isPdf => contentType == 'application/pdf';

  static const sourceLabels = {
    'pdf_text': 'Metinli PDF — okunan alanlar kontrol edilmeli',
    'pdf_scanned': 'Taranmış PDF — alanlar elle girilir',
    'image': 'Fotoğraf — alanlar elle girilir',
    'ubl_xml': 'e-Fatura XML — yapısal okundu',
  };

  static const statusLabels = {
    'draft': 'Taslak',
    'confirmed': 'Onaylandı',
    'discarded': 'Vazgeçildi',
  };
}

/// Taslaktan doğan kayıtların izi: gelen faturalar (ters kayıtlılar dahil)
/// ve stok hareketleri.
class DraftLedger {
  final DocumentDraft draft;
  final List<Map<String, dynamic>> invoices;
  final List<Map<String, dynamic>> movements;
  final int expenseLines;

  const DraftLedger({
    required this.draft,
    required this.invoices,
    required this.movements,
    required this.expenseLines,
  });

  factory DraftLedger.fromJson(Map<String, dynamic> json) => DraftLedger(
    draft: DocumentDraft.fromJson(Map<String, dynamic>.from(json['draft'])),
    invoices: [
      for (final e in (json['invoices'] as List? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ],
    movements: [
      for (final e in (json['movements'] as List? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ],
    expenseLines: json['expense_lines'] as int? ?? 0,
  );
}

class DraftSummary {
  final int id;
  final String? originalName;
  final String sourceKind;
  final String status;
  final String? supplierName;
  final String? invoiceNumber;
  final String? grandTotal;
  final String? currency;
  final int flagCount;
  final DateTime createdAt;

  const DraftSummary({
    required this.id,
    required this.originalName,
    required this.sourceKind,
    required this.status,
    required this.supplierName,
    required this.invoiceNumber,
    required this.grandTotal,
    required this.currency,
    required this.flagCount,
    required this.createdAt,
  });

  factory DraftSummary.fromJson(Map<String, dynamic> json) => DraftSummary(
    id: json['id'] as int,
    originalName: json['original_name'] as String?,
    sourceKind: json['source_kind'] as String,
    status: json['status'] as String,
    supplierName: json['supplier_name'] as String?,
    invoiceNumber: json['invoice_number'] as String?,
    grandTotal: json['grand_total']?.toString(),
    currency: json['currency'] as String?,
    flagCount: json['flag_count'] as int? ?? 0,
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}

/// Belge yükleme ve taslak düzenleme. Belge yalnız bu sunucuya gider; dış
/// bir modele/OCR servisine gönderilmez.
class DocumentDraftService {
  static final _random = Random.secure();

  static String newClientUid() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<List<DraftSummary>> list() async {
    final res = await ApiClient.instance.get('/documents/drafts');
    return (res.data as List)
        .map((e) => DraftSummary.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<DocumentDraft> upload({
    required String clientUid,
    required Uint8List bytes,
    String? fileName,
  }) async {
    final res = await ApiClient.instance.post(
      '/documents/drafts',
      data: {
        'client_uid': clientUid,
        'file_name': fileName,
        'data_base64': base64Encode(bytes),
      },
    );
    return DocumentDraft.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<DocumentDraft> get(int id) async {
    final res = await ApiClient.instance.get('/documents/drafts/$id');
    return DocumentDraft.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<DocumentDraft> update(
    int id,
    Map<String, dynamic> fields, {
    List<String> reviewed = const [],
  }) async {
    final res = await ApiClient.instance.patch(
      '/documents/drafts/$id',
      data: {'fields': fields, 'reviewed': reviewed},
    );
    return DocumentDraft.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<DocumentDraft> discard(int id) async {
    final res = await ApiClient.instance.post('/documents/drafts/$id/discard');
    return DocumentDraft.fromJson(Map<String, dynamic>.from(res.data));
  }

  /// Onay: gelen fatura + kalemler + stok girişi sunucuda tek işlemde yazılır.
  /// Aynı [idempotencyKey] ile tekrar gönderim ikinci kayıt açmaz.
  Future<DraftLedger> confirm(
    int id, {
    required String idempotencyKey,
    String? dueDate,
    bool paid = false,
    String? notes,
  }) async {
    final res = await ApiClient.instance.post(
      '/documents/drafts/$id/confirm',
      data: {
        'idempotency_key': idempotencyKey,
        'due_date': dueDate,
        'paid': paid,
        if ((notes ?? '').trim().isNotEmpty) 'notes': notes!.trim(),
      },
    );
    return DraftLedger.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<DraftLedger> reverse(int id, String reason) async {
    final res = await ApiClient.instance.post(
      '/documents/drafts/$id/reverse',
      data: {'reason': reason},
    );
    return DraftLedger.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<DraftLedger> ledger(int id) async {
    final res = await ApiClient.instance.get('/documents/drafts/$id/ledger');
    return DraftLedger.fromJson(Map<String, dynamic>.from(res.data));
  }

  Future<bool> suggestionsEnabled() async {
    final res = await ApiClient.instance.get('/documents/settings');
    return (res.data as Map)['suggestions_enabled'] == true;
  }

  Future<bool> setSuggestionsEnabled(bool enabled) async {
    final res = await ApiClient.instance.put(
      '/documents/settings',
      data: {'suggestions_enabled': enabled},
    );
    return (res.data as Map)['suggestions_enabled'] == true;
  }

  Future<List<Map<String, dynamic>>> rules() async {
    final res = await ApiClient.instance.get('/documents/rules');
    return [
      for (final e in res.data as List) Map<String, dynamic>.from(e as Map),
    ];
  }

  Future<void> setRuleEnabled(int id, bool enabled) async {
    await ApiClient.instance.patch(
      '/documents/rules/$id',
      data: {'is_enabled': enabled},
    );
  }

  Future<void> deleteRule(int id) async {
    await ApiClient.instance.delete('/documents/rules/$id');
  }

  Future<List<Map<String, dynamic>>> corrections() async {
    final res = await ApiClient.instance.get('/documents/corrections');
    return [
      for (final e in res.data as List) Map<String, dynamic>.from(e as Map),
    ];
  }

  Future<Uint8List> content(int id) async {
    final res = await ApiClient.instance.get<List<int>>(
      '/documents/drafts/$id/content',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(res.data ?? const []);
  }
}
