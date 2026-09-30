import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'app_theme.dart';
import 'branding.dart';
import 'constants.dart';
import 'storage.dart';

/// Yerel Teklif Pro sunucusunun (FastAPI) ayakta olup olmadığını denetler.
///
/// TP-019L: Teklif Pro yereldir; çalışmak için internet değil, bu makinedeki
/// sunucu gerekir. Eskiden dış web sitesine istek atılıp internet yoksa
/// program "İnternet bağlantısı gerekli" diye kilitleniyordu.
class InternetHealthService {
  InternetHealthService({Dio? client, bool? localServer})
    : localServer = localServer ?? isLocalUrl(AppConstants.baseUrl),
      _client =
          client ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 3),
              receiveTimeout: const Duration(seconds: 3),
              followRedirects: false,
              validateStatus: (status) => status != null,
            ),
          );

  final Dio _client;

  /// true: sunucu bu bilgisayarda (TeklifPro.bat açar). false: merkezi
  /// sunucu (ör. https://teklif.gudeteknoloji.com) — internet gerekir.
  final bool localServer;

  /// Bu bilgisayardaki Teklif Pro sunucusu (port 8055). `flutter run -d chrome`
  /// gibi yerel geliştirme sunucuları (başka port, /api/ canlıya iletilir) değil.
  static bool isLocalUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final host = uri.host;
    final local = host == '127.0.0.1' || host == 'localhost' || host == '::1';
    return local && uri.port == 8055;
  }

  /// Sunucu kapalıyken bu aralıkla kendiliğinden yeniden denenir.
  static const retryInterval = Duration(seconds: 4);

  Future<bool> hasInternet() => isServerUp();

  Future<bool> isServerUp() async {
    try {
      final response = await _client.get('${AppConstants.baseUrl}/health');
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}

class AppInternetGate extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final InternetHealthService? service;

  const AppInternetGate({
    super.key,
    required this.child,
    this.enabled = true,
    this.service,
  });

  @override
  State<AppInternetGate> createState() => _AppInternetGateState();
}

class _AppInternetGateState extends State<AppInternetGate> {
  late final InternetHealthService _service =
      widget.service ?? InternetHealthService();
  Timer? _retryTimer;
  bool _checking = true;
  bool _serverUp = true;
  bool _retryingSession = false;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) {
      _checking = false;
      return;
    }
    _check();
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final up = await _service.isServerUp();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _serverUp = up;
    });
    _retryTimer?.cancel();
    if (up) {
      await _retryStoredSessionIfNeeded();
    } else {
      // Sunucu yeni açılıyor olabilir: kullanıcı beklemeden kendiliğinden dener.
      _retryTimer = Timer(InternetHealthService.retryInterval, _check);
    }
  }

  Future<void> _retryStoredSessionIfNeeded() async {
    if (_retryingSession || !mounted) return;
    final auth = context.read<AuthProvider>();
    if (auth.isLoggedIn || Storage.getToken() == null) return;

    _retryingSession = true;
    try {
      await auth.tryAutoLogin();
    } finally {
      _retryingSession = false;
    }
  }

  Future<void> _retryNow() async {
    setState(() => _checking = true);
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_serverUp) return widget.child;
    return ServerUnavailableScreen(
      onRetry: _retryNow,
      localServer: _service.localServer,
    );
  }
}

class ServerUnavailableScreen extends StatelessWidget {
  final Future<void> Function() onRetry;
  final bool localServer;

  const ServerUnavailableScreen({
    super.key,
    required this.onRetry,
    this.localServer = true,
  });

  static const logHint = r'Teklif Pro klasöründe logs\backend.err.log';
  static const localMessage =
      'Teklif Pro sunucusu bu bilgisayarda çalışmıyor ya da henüz açılıyor. '
      'İnternet gerekmez. Programı masaüstündeki "Teklif Pro" '
      'kısayolu (TeklifPro.bat) ile açın; birkaç saniyede bir '
      'kendiliğinden yeniden denenir.';
  static const centralMessage =
      'Teklif Pro sunucusuna bağlanılamadı. İnternet bağlantınızı kontrol '
      'edin; birkaç saniyede bir kendiliğinden yeniden denenir.';
  static const centralHint =
      'Sorun sürerse sistem yöneticisine haber verin. Girdiğiniz kayıtlar '
      'sunucuda saklanır; bağlantı gelince kaldığınız yerden devam edersiniz.';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.primaryDark,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppTheme.primaryDark,
              AppTheme.primary,
              AppTheme.secondary,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            // Alçak pencerede kart taşmaz, kaydırılır.
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          Branding.logoWideAsset,
                          height: 64,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Sunucuya ulaşılamıyor',
                          key: ValueKey('server_unavailable_title'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textDark,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          localServer ? localMessage : centralMessage,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppTheme.textMedium,
                            height: 1.55,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FBFD),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFD8E3EE)),
                          ),
                          child: Text(
                            localServer
                                ? 'Sorun sürerse sunucu kaydına bakın:\n$logHint'
                                : centralHint,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.textDark,
                              height: 1.45,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => onRetry(),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Tekrar Dene'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
