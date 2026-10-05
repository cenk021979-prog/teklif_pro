import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/screens/documents/document_rules_screen.dart';
import 'package:teklif_pro/services/document_draft_service.dart';

/// TP-025: düzeltme kitaplığı ekranı — model eğitimi gibi sunulmaz,
/// kurallar tek tek ve topluca kapatılabilir.
void main() {
  testWidgets('kurallar ve düzeltmeler listelenir; anahtarlar sunucuya gider', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeRules();
    await tester.pumpWidget(
      MaterialApp(home: DocumentRulesScreen(service: service)),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Yapay zekâ eğitimi değildir'), findsOneWidget);
    expect(find.text('VKN 1112223334'), findsOneWidget);
    expect(
      find.textContaining('"rj45 konnektor" → RJ45 Konnektör'),
      findsOneWidget,
    );
    expect(find.textContaining('1 birim = 100 stok birimi'), findsOneWidget);
    expect(
      find.textContaining('Satıcı: Kablo Dünyası A.Ş. → Kablo Dünyası Ltd'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('document_rule_switch_2')));
    await tester.pumpAndSettle();
    expect(service.toggles, [(2, false)]);

    await tester.tap(
      find.byKey(const ValueKey('documents_suggestions_switch')),
    );
    await tester.pumpAndSettle();
    expect(service.enabledCalls, [false]);
  });
}

class _FakeRules extends DocumentDraftService {
  final toggles = <(int, bool)>[];
  final enabledCalls = <bool>[];
  bool enabled = true;

  @override
  Future<bool> suggestionsEnabled() async => enabled;

  @override
  Future<bool> setSuggestionsEnabled(bool value) async {
    enabledCalls.add(value);
    return enabled = value;
  }

  @override
  Future<List<Map<String, dynamic>>> rules() async => [
    {
      'id': 1,
      'supplier_key': 'vkn:1112223334',
      'kind': 'supplier_name',
      'source_text': '',
      'target_product_id': null,
      'target_product_name': null,
      'target_value': 'Kablo Dünyası Ltd',
      'stock_factor': null,
      'is_enabled': true,
      'uses_count': 3,
    },
    {
      'id': 2,
      'supplier_key': 'vkn:1112223334',
      'kind': 'product_match',
      'source_text': 'rj45 konnektor',
      'target_product_id': 10,
      'target_product_name': 'RJ45 Konnektör',
      'target_value': null,
      'stock_factor': 100.0,
      'is_enabled': true,
      'uses_count': 1,
    },
  ];

  @override
  Future<void> setRuleEnabled(int id, bool enabled) async =>
      toggles.add((id, enabled));

  @override
  Future<List<Map<String, dynamic>>> corrections() async => [
    {
      'id': 1,
      'draft_id': 4,
      'supplier_key': 'vkn:1112223334',
      'field': 'supplier_name',
      'extracted_value': 'Kablo Dünyası A.Ş.',
      'confirmed_value': 'Kablo Dünyası Ltd',
    },
  ];
}
