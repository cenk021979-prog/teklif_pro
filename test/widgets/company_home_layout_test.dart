import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teklif_pro/core/app_theme.dart';
import 'package:teklif_pro/screens/home/company_home_screen.dart';

/// Tanıtım sayfası telefon genişliğinde taşmamalı (Android emülatörü 411 dp:
/// üst başlıkta şirket adı + Giriş/menü, kahraman rozetinde uzun metin).
/// Ölçüm cihazdakiyle aynı olsun diye uygulamanın gerçek yazı tipi yüklenir
/// (test yazı tipi her harfi kare çizer, metinleri olduğundan geniş ölçer).
Future<void> _loadAppFonts() async {
  const files = [
    'NotoSans-Regular.ttf',
    'NotoSans-Medium.ttf',
    'NotoSans-SemiBold.ttf',
    'NotoSans-Bold.ttf',
  ];
  for (final family in ['NotoSans', 'Roboto']) {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('assets/fonts/noto/$file').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadAppFonts);

  for (final width in [360.0, 411.0, 768.0, 1024.0, 1280.0, 1920.0]) {
    testWidgets('tanıtım sayfası ${width.toInt()} px genişlikte taşmaz', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light, home: const CompanyHomeScreen()),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Giriş'), findsWidgets);
    });
  }
}
