import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teklif_pro/core/api_client.dart';
import 'package:teklif_pro/providers/auth_provider.dart';
import 'package:teklif_pro/screens/accounting/accounting_screen.dart';

void main() {
  testWidgets(
    'accounting screen lists services, approves visit, and submits payment and incoming invoice',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Map<String, dynamic>? approvalPayload;
      int? approvedVisitId;
      Map<String, dynamic>? paymentPayload;
      Map<String, dynamic>? incomingInvoicePayload;

      final interceptor = InterceptorsWrapper(
        onRequest: (options, handler) {
          Object data = [];
          if (options.path == '/accounting/services') {
            data = [
              {
                'visit_id': 42,
                'service_code': 'SRV260927-000042',
                'customer_id': 1,
                'customer_name': 'Test Firma',
                'charge_type': 'paid',
                'grand_total_usd': 120.0,
                'grand_total': 4550.0,
                'has_exchange_rate': true,
                'completed_date': '2026-09-27T10:00:00Z',
                'approval': approvedVisitId == 42
                    ? {
                        'id': 7,
                        'visit_id': 42,
                        'customer_id': 1,
                        'customer_name': 'Test Firma',
                        'service_code': 'SRV260927-000042',
                        'charge_type': 'paid',
                        'currency': 'TRY',
                        'amount': 4550.0,
                        'created_at': '2026-09-27T10:05:00Z',
                      }
                    : null,
              },
            ];
          } else if (options.path == '/accounting/services/42/approve') {
            approvedVisitId = 42;
            approvalPayload = Map<String, dynamic>.from(options.data as Map);
            data = {'id': 7};
          } else if (options.path == '/customers/') {
            data = [
              {'id': 1, 'company_name': 'Test Firma'},
            ];
          } else if (options.path == '/accounting/payments') {
            paymentPayload = Map<String, dynamic>.from(options.data as Map);
            data = {};
          } else if (options.path == '/accounting/incoming-invoices' &&
              options.method == 'POST') {
            incomingInvoicePayload = Map<String, dynamic>.from(
              options.data as Map,
            );
            data = {};
          }
          handler.resolve(
            Response(requestOptions: options, statusCode: 200, data: data),
          );
        },
      );
      ApiClient.instance.interceptors.add(interceptor);
      addTearDown(() => ApiClient.instance.interceptors.remove(interceptor));

      final auth = AuthProvider();
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: const MaterialApp(home: AccountingScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Service approval flow
      expect(find.textContaining('SRV260927-000042'), findsOneWidget);
      expect(find.textContaining('4.550 TL'), findsOneWidget);
      expect(find.textContaining('USD'), findsNothing);
      await tester.tap(find.text('Muhasebeye Onayla'));
      await tester.pumpAndSettle();
      expect(find.text('Para birimi'), findsNothing);
      await tester.tap(find.text('Onayla'));
      await tester.pumpAndSettle();
      expect(approvedVisitId, 42);
      // TP-019D: servis cariye yalnız TL final bedelle yazılır.
      expect(approvalPayload!['currency'], 'TRY');
      expect(find.textContaining('Onaylandı'), findsOneWidget);

      // 2. Payment flow
      await tester.ensureVisible(find.text('Firma Bakiyeleri'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Firma Bakiyeleri'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tahsilat Gir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test Firma').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Tutar'),
        '25,50',
      );
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(paymentPayload!['customer_id'], 1);
      expect(paymentPayload!['amount'], 25.5);
      expect(paymentPayload!['currency'], 'USD');
      expect(paymentPayload!['idempotency_key'], hasLength(36));

      // 3. Incoming invoice flow
      await tester.ensureVisible(find.text('Gelen Faturalar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gelen Faturalar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gelen Fatura Ekle'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Tedarikçi'),
        'Tedarik A.Ş.',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Fatura numarası'),
        'FTR-001',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Tutar'),
        '1500',
      );
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(incomingInvoicePayload!['supplier'], 'Tedarik A.Ş.');
      expect(incomingInvoicePayload!['invoice_number'], 'FTR-001');
      expect(incomingInvoicePayload!['amount'], 1500.0);
      expect(tester.takeException(), isNull);
    },
  );
}
