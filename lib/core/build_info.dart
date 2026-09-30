import 'package:flutter/foundation.dart';

/// Bu uygulamanın hangi koddan derlendiği (TP-020G).
///
/// Değerler `launcher\prepare_release.ps1` tarafından `--dart-define` ile
/// verilir; kaynak koda dosya yazılmaz, working tree kirlenmez. Elle
/// `flutter run` ile açılan sürümde "geliştirme" görünür.
class BuildInfo {
  static const version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: 'geliştirme',
  );
  static const commit = String.fromEnvironment('BUILD_COMMIT');
  static const date = String.fromEnvironment('BUILD_DATE');
  static const dirty = bool.fromEnvironment('BUILD_DIRTY');

  static String get mode => kReleaseMode
      ? 'release'
      : kProfileMode
      ? 'profile'
      : 'debug';

  /// Tek satır özet: "1.0.0+1 · 7b37c37 (dirty) · release".
  static String get label => [
    version,
    if (commit.isNotEmpty) dirty ? '$commit (dirty)' : commit,
    mode,
  ].join(' · ');
}
