import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/services/customer_delete_verification_service.dart';

const _unsupportedMessage =
    'Bu sunucuda müşteri silme doğrulaması desteklenmiyor. '
    'Müşteri ve bağlı kayıtlar silinmedi.';

Future<void> _expectUnsupportedWithoutNetwork(
  Future<Object?> Function() operation,
) async {
  var networkAttempts = 0;
  await HttpOverrides.runZoned(
    () async {
      // Oturum/depolama kurulumu yapılmaz: kapalı özellik bunlara bağlı değildir.
      await expectLater(
        operation(),
        throwsA(
          isA<CustomerDeleteVerificationException>().having(
            (error) => error.message,
            'message',
            _unsupportedMessage,
          ),
        ),
      );
    },
    createHttpClient: (_) {
      networkAttempts += 1;
      throw StateError('Müşteri silme doğrulaması ağ isteği gönderemez');
    },
  );
  expect(networkAttempts, 0, reason: 'Doğrulama veya silme isteği yapılmamalı');
}

void main() {
  test('sendCode rejects without creating a challenge or accessing network', () {
    return _expectUnsupportedWithoutNetwork(
      () => CustomerDeleteVerificationService().sendCode(
        customerId: 42,
        companyName: 'Örnek Firma',
      ),
    );
  });

  test('verifyAndDelete rejects direct calls without accessing network', () {
    return _expectUnsupportedWithoutNetwork(
      () => CustomerDeleteVerificationService().verifyAndDelete(
        requestId: 'previous-challenge',
        code: '1234',
      ),
    );
  });
}
