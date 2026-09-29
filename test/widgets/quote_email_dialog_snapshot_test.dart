import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/models/customer.dart';
import 'package:teklif_pro/models/quote.dart';
import 'package:teklif_pro/screens/quotes/quote_ui_actions.dart';

Quote _quote({String? customerEmail}) {
  return Quote(
    id: 7,
    customerId: 12,
    quoteCode: 'TK260921-07',
    title: 'Snapshot E-posta Testi',
    customerEmail: customerEmail,
    subtotalUsd: 0,
    subtotal: 0,
    vatTotalUsd: 0,
    vatTotal: 0,
    totalAmountUsd: 0,
    totalAmount: 0,
    status: 'draft',
    pricesIncludeVat: false,
    createdAt: DateTime(2026, 9, 21),
    items: const [],
  );
}

// R0 kaydedildikten sonra Customer kartındaki e-posta değişmiş.
const _liveCustomer = Customer(
  id: 12,
  fullName: 'Yeni Unvan Teknoloji Ltd.',
  email: 'yeni@unvan.com',
);

Future<void> _openDialog(
  WidgetTester tester, {
  required Quote quote,
  required Customer? customer,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => QuoteUiActions.showSendEmailDialog(
                context,
                quote: quote,
                customer: customer,
              ),
              child: const Text('Aç'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Aç'));
  await tester.pumpAndSettle();
}

String _recipientText(WidgetTester tester) {
  final field = tester.widget<TextFormField>(
    find.widgetWithText(TextFormField, 'Alıcı E-posta'),
  );
  return field.controller!.text;
}

void main() {
  testWidgets(
    'e-posta dialog varsayılanı canlı müşteri değişse de teklif snapshot e-postasıdır',
    (tester) async {
      await _openDialog(
        tester,
        quote: _quote(customerEmail: 'ahmet@hedef.com'),
        customer: _liveCustomer,
      );

      expect(_recipientText(tester), 'ahmet@hedef.com');
    },
  );

  testWidgets(
    'snapshot e-postası boş legacy teklifte canlı müşteri e-postasına düşer',
    (tester) async {
      await _openDialog(
        tester,
        quote: _quote(customerEmail: '  '),
        customer: _liveCustomer,
      );

      expect(_recipientText(tester), 'yeni@unvan.com');
    },
  );

  testWidgets('kullanıcı alıcı adresini manuel değiştirebilir', (tester) async {
    await _openDialog(
      tester,
      quote: _quote(customerEmail: 'ahmet@hedef.com'),
      customer: _liveCustomer,
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alıcı E-posta'),
      'baska@adres.com',
    );
    await tester.pump();

    expect(_recipientText(tester), 'baska@adres.com');
  });
}
