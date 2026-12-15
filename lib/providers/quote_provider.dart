import 'package:flutter/material.dart';

import '../core/api_exception.dart';
import '../core/app_notifications.dart';
import '../models/quote.dart';
import '../services/quote_service.dart';

class QuoteProvider extends ChangeNotifier {
  final _service = QuoteService();
  List<Quote> _items = [];
  bool _loading = false;
  String? _error;
  Quote? _lastSavedQuote;
  Quote? _pendingWarningQuote;
  int _warningVisit = 0;

  // Tarayıcı geçmişinde fiyat bilgisi yerine yalnızca ziyaret numarası taşınır.
  int? stagePricingWarnings(Quote? saved) {
    _pendingWarningQuote = saved != null && saved.pricingWarnings.isNotEmpty
        ? saved
        : null;
    return _pendingWarningQuote == null ? null : ++_warningVisit;
  }

  List<String> takePricingWarnings(int quoteId, Object? visit) {
    final saved = _pendingWarningQuote;
    if (saved == null || saved.id != quoteId || visit != _warningVisit) {
      return const [];
    }
    _pendingWarningQuote = null;
    return saved.pricingWarnings;
  }

  List<Quote> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  Quote? get lastSavedQuote => _lastSavedQuote;

  // History loads may append older or archived rows in any order.
  List<Quote> get currentQuotes {
    final current = <int, Quote>{};
    for (final quote in items) {
      if (!quote.isActive) continue;
      final root = quote.rootQuoteId ?? quote.id;
      final prior = current[root];
      if (prior == null || quote.revisionNumber > prior.revisionNumber) {
        current[root] = quote;
      }
    }
    return items
        .where((q) => identical(current[q.rootQuoteId ?? q.id], q))
        .toList();
  }

  List<Quote> revisionChainFor(Quote quote) {
    final rootId = quote.rootQuoteId ?? quote.id;
    final chain = items
        .where((item) => item.id == rootId || item.rootQuoteId == rootId)
        .toList()
      ..sort((a, b) => a.revisionNumber.compareTo(b.revisionNumber));
    if (chain.isEmpty) {
      return [quote];
    }
    return chain;
  }

  bool isHistoricalRevision(Quote quote) {
    final chain = revisionChainFor(quote);
    return !quote.isActive ||
        chain.any((q) => q.isActive && q.revisionNumber > quote.revisionNumber);
  }

  int nextRevisionNumberFor(Quote quote) {
    final chain = revisionChainFor(quote);
    final maxRev =
        chain.isEmpty ? quote.revisionNumber : chain.last.revisionNumber;
    return maxRev + 1;
  }

  Future<List<Quote>> loadRevisions(int id) async {
    try {
      final revs = await _service.revisions(id);
      var changed = false;
      for (final rev in revs) {
        final idx = _items.indexWhere((e) => e.id == rev.id);
        if (idx != -1) {
          _items[idx] = rev;
          changed = true;
        } else {
          _items.add(rev);
          changed = true;
        }
      }
      if (changed) {
        notifyListeners();
      }
      return revs;
    } catch (_) {
      return const [];
    }
  }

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

  Future<Quote?> create(Map<String, dynamic> data) async {
    final q = await _service.create(data);
    _lastSavedQuote = q;
    _items.insert(0, q);
    notifyListeners();
    await AppNotifications.instance.notify(
      AppNotificationTopic.quoteLifecycle,
      title: 'Yeni teklif hazırlandı',
      body: '${q.title} için ${q.quoteCode ?? 'yeni teklif'} oluşturuldu.',
    );
    return q;
  }

  Future<Quote?> update(int id, Map<String, dynamic> data) async {
    final previous = _items.where((e) => e.id == id).firstOrNull;
    final q = await _service.update(id, data);
    _lastSavedQuote = q;
    if (q.id == id) {
      final idx = _items.indexWhere((e) => e.id == id);
      if (idx != -1) _items[idx] = q;
    } else {
      final existingIdx = _items.indexWhere((e) => e.id == q.id);
      if (existingIdx != -1) {
        _items[existingIdx] = q;
      } else {
        _items.insert(0, q);
      }
    }
    notifyListeners();
    await AppNotifications.instance.notify(
      AppNotificationTopic.quoteLifecycle,
      title: q.id != id
          ? 'Yeni revizyon oluşturuldu'
          : (previous?.status != q.status
                ? 'Teklif durumu güncellendi'
                : 'Teklif güncellendi'),
      body: q.id != id
          ? '${q.title} için ${q.quoteCode ?? q.revisionLabel} oluşturuldu.'
          : (previous?.status != q.status
                ? '${q.title} durumu ${q.statusLabel} oldu.'
                : '${q.title} teklifi güncellendi.'),
    );
    return q;
  }

  Future<void> delete(int id) async {
    await _service.delete(id);
    _items.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  Future<void> updateStatus(int id, String status) async {
    final q = await _service.updateStatus(id, status);
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx != -1) _items[idx] = q;
    notifyListeners();
    await AppNotifications.instance.notify(
      AppNotificationTopic.quoteLifecycle,
      title: 'Teklif durumu güncellendi',
      body: '${q.title} durumu ${q.statusLabel} oldu.',
    );
  }

  Future<Quote> createRevision(int id) async {
    final newRev = await _service.createRevision(id);
    _items.insert(0, newRev);
    notifyListeners();
    await AppNotifications.instance.notify(
      AppNotificationTopic.quoteLifecycle,
      title: 'Yeni revizyon oluşturuldu',
      body: '${newRev.title} için ${newRev.quoteCode ?? 'yeni revizyon'} hazırlandı.',
    );
    return newRev;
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
    final quote = _items.where((e) => e.id == id).firstOrNull;
    await AppNotifications.instance.notify(
      AppNotificationTopic.quoteDelivery,
      title: 'Teklif mail ile gönderildi',
      body: '${quote?.title ?? 'Teklif'} belgesi $email adresine gönderildi.',
    );
  }
}
