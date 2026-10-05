import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_exception.dart';
import '../../core/app_theme.dart';
import '../../core/build_info.dart';
import '../../core/folder_actions.dart';
import '../../services/system_service.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_shell.dart';
import 'widgets/service_fee_settings_card.dart';

/// Yedek & Sistem (TP-020E): sürüm, sunucu, veritabanı, yerel/harici yedek.
///
/// Geri yükleme bilerek bu ekranda yok: yanlışlıkla canlı veritabanının
/// üzerine yazılmasın diye belgelenmiş komut yolu gösterilir.
class SystemStatusScreen extends StatefulWidget {
  final SystemService? service;

  const SystemStatusScreen({super.key, this.service});

  @override
  State<SystemStatusScreen> createState() => _SystemStatusScreenState();
}

class _SystemStatusScreenState extends State<SystemStatusScreen> {
  late final SystemService _service = widget.service ?? SystemService();
  final _pathCtrl = TextEditingController();
  Map<String, dynamic>? _status;
  String? _loadError;
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _section(String key) =>
      Map<String, dynamic>.from((_status?[key] as Map?) ?? const {});

  void _apply(Map<String, dynamic> status) {
    _status = status;
    final path = _section('external_backup')['path'] as String?;
    if (path != null && _pathCtrl.text.trim().isEmpty) _pathCtrl.text = path;
  }

  Future<void> _load() async {
    try {
      final status = await _service.status();
      if (!mounted) return;
      setState(() {
        _apply(status);
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = parseApiError(e));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (e) {
      _say(parseApiError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  Future<void> _backupNow() => _run(() async {
    final result = await _service.backupNow();
    setState(() => _apply(Map<String, dynamic>.from(result['status'] as Map)));
    final local = Map<String, dynamic>.from(result['local'] as Map);
    final external = Map<String, dynamic>.from(result['external'] as Map);
    final file = _fileName(local['file'] as String?);
    switch (external['state']) {
      case 'ok':
        _say('Yerel ve harici yedek alındı ($file).');
      case 'failed':
        // Yanıltıcı "başarılı" yok: harici hata açıkça söylenir.
        _say(external['error'] as String, error: true);
      default:
        _say('Yerel yedek alındı ($file). Harici yedek kapalı.');
    }
  });

  Future<void> _testTarget() => _run(() async {
    final path = _pathCtrl.text.trim();
    if (path.isEmpty) {
      _say('Önce bir klasör seçin.', error: true);
      return;
    }
    final result = await _service.testExternal(path);
    if (result['ok'] == true) {
      final free = (result['free_bytes'] as num?) ?? 0;
      _say(
        'Yazma testi başarılı: ${result['root']} '
        '(boş alan ${(free / 1073741824).toStringAsFixed(1)} GB).',
      );
    } else {
      _say('Yazma testi başarısız: ${result['error']}', error: true);
    }
  });

  Future<void> _setExternal(bool enabled) => _run(() async {
    final path = _pathCtrl.text.trim();
    final status = await _service.setExternal(
      enabled: enabled,
      path: path.isEmpty ? null : path,
    );
    setState(() => _apply(status));
    _say(
      enabled
          ? 'Harici yedek açıldı. Program her açılışta bu hafta/ay için yedek yoksa alır.'
          : 'Harici yedek kapatıldı. Yerel yedek devam ediyor.',
    );
  });

  Future<void> _pickFolder() async {
    final picked = await FolderActions.pick(initial: _pathCtrl.text.trim());
    if (picked != null && mounted) setState(() => _pathCtrl.text = picked);
  }

  Future<void> _open(String? path) async {
    if (path == null || !await FolderActions.open(path)) {
      _say('Klasör açılamadı: ${path ?? '-'}', error: true);
    }
  }

  static String _fileName(String? path) =>
      path == null ? '-' : path.split(RegExp(r'[\\/]')).last;

  static String _when(Object? iso) {
    final parsed = iso is String ? DateTime.tryParse(iso) : null;
    return parsed == null
        ? 'Henüz yok'
        : DateFormat('dd.MM.yyyy HH:mm', 'tr_TR').format(parsed);
  }

  static String _size(Object? bytes) {
    final b = (bytes as num?)?.toDouble() ?? 0;
    return b >= 1048576
        ? '${(b / 1048576).toStringAsFixed(1)} MB'
        : '${(b / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppOperationAppBar(title: 'Yedek & Sistem'),
      drawer: const AppDrawer(currentRoute: '/system'),
      body: _status == null
          ? Center(
              child: _loadError == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Sistem durumu alınamadı: $_loadError'),
                        TextButton(
                          onPressed: _load,
                          child: const Text('Tekrar Dene'),
                        ),
                      ],
                    ),
            )
          : AppScrollableBody(
              maxWidth: 920,
              children: [
                if (_message != null) ...[
                  _Banner(text: _message!, error: _messageIsError),
                  const SizedBox(height: 12),
                ],
                _backupCard(),
                const SizedBox(height: 16),
                _externalCard(),
                const SizedBox(height: 16),
                _systemCard(),
                const SizedBox(height: 16),
                const ServiceFeeSettingsCard(),
                const SizedBox(height: 16),
                _restoreCard(),
              ],
            ),
    );
  }

  Widget _backupCard() {
    final local = _section('local_backup');
    return AppSectionCard(
      icon: Icons.backup_outlined,
      title: 'Yerel Yedek',
      children: [
        _Kv('Son başarılı', _when(local['last_success_at'])),
        _Kv('Son dosya', _fileName(local['last_file'] as String?)),
        _Kv('Saklama', '${local['policy'] ?? '-'}'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              key: const ValueKey('system_backup_now'),
              onPressed: _busy ? null : _backupNow,
              icon: const Icon(Icons.save_alt_rounded),
              label: const Text('Şimdi Yedekle'),
            ),
            if (FolderActions.supported)
              OutlinedButton.icon(
                onPressed: () => _open(local['root'] as String?),
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('Yedek Klasörünü Aç'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _externalCard() {
    final ext = _section('external_backup');
    final enabled = ext['enabled'] == true;
    final error = ext['last_error'] is Map
        ? (ext['last_error'] as Map)['message'] as String?
        : null;
    return AppSectionCard(
      icon: Icons.cloud_sync_outlined,
      title: 'Harici Yedek',
      description:
          'İsteğe bağlı. OneDrive / Google Drive Desktop klasörü, USB disk ya da ağ klasörü seçin. '
          'Program yalnız klasöre dosya yazar; hesap bilgisi istemez.',
      children: [
        SwitchListTile(
          key: const ValueKey('system_external_switch'),
          contentPadding: EdgeInsets.zero,
          title: Text(enabled ? 'Açık' : 'Kapalı'),
          subtitle: Text(
            'Saklama: ${ext['policy'] ?? '5 haftalık · 12 aylık'}',
          ),
          value: enabled,
          onChanged: _busy ? null : _setExternal,
        ),
        TextField(
          key: const ValueKey('system_external_path'),
          controller: _pathCtrl,
          decoration: const InputDecoration(
            labelText: 'Yedek klasörü',
            hintText: r'Ör. C:\Users\...\OneDrive\TeklifPro',
            prefixIcon: Icon(Icons.folder_outlined),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (FolderActions.supported)
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickFolder,
                icon: const Icon(Icons.drive_folder_upload_outlined),
                label: const Text('Klasör Seç'),
              ),
            OutlinedButton.icon(
              key: const ValueKey('system_external_test'),
              onPressed: _busy ? null : _testTarget,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Test Et'),
            ),
            if (FolderActions.supported && ext['root'] != null)
              OutlinedButton.icon(
                onPressed: () => _open(ext['root'] as String?),
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('Harici Klasörü Aç'),
              ),
          ],
        ),
        if (enabled || ext['last_success_at'] != null) ...[
          _Kv('Son başarılı', _when(ext['last_success_at'])),
          _Kv('Son yedek', _fileName(ext['last_snapshot'] as String?)),
        ],
        if (error != null)
          _Banner(
            key: const ValueKey('system_external_error'),
            text: error,
            error: true,
          ),
      ],
    );
  }

  Widget _systemCard() {
    final db = _section('database');
    final build = _section('build');
    final integrity = db['integrity'] as String?;
    return AppSectionCard(
      icon: Icons.monitor_heart_outlined,
      title: 'Sistem',
      children: [
        _Kv('Uygulama', BuildInfo.label),
        if (BuildInfo.date.isNotEmpty) _Kv('Derleme tarihi', BuildInfo.date),
        if (build.isNotEmpty && build['commit'] != BuildInfo.commit)
          _Kv('Release klasörü', '${build['version']} · ${build['commit']}'),
        const _Kv('Sunucu', 'Çalışıyor'),
        _Kv('Veritabanı', '${db['path'] ?? '-'}'),
        _Kv(
          'Boyut / bütünlük',
          '${_size(db['size'])} · ${integrity == 'ok' ? 'sağlam' : (integrity ?? '-')}',
          warn: integrity != null && integrity != 'ok',
        ),
        _Kv('Veritabanı sürümü', '${db['alembic'] ?? '-'}'),
        if (FolderActions.supported)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => _open(_status?['logs_dir'] as String?),
              icon: const Icon(Icons.article_outlined),
              label: const Text('Kayıt Klasörünü Aç'),
            ),
          ),
      ],
    );
  }

  Widget _restoreCard() {
    return AppSectionCard(
      icon: Icons.settings_backup_restore_outlined,
      title: 'Geri Yükleme',
      children: [
        Text(
          'Geri yükleme canlı verinin yerine geçtiği için programdan tek tıkla '
          'yapılmaz. Program kapalıyken belgedeki komutla yapılır; araç önce '
          'mevcut veritabanının güvenlik kopyasını alır.\n\n'
          'Adımlar: ${_status?['restore_doc'] ?? r'docs\operations\backup_and_restore.md'}',
          style: const TextStyle(fontSize: 13, color: AppTheme.textMedium),
        ),
      ],
    );
  }
}

class _Kv extends StatelessWidget {
  final String label;
  final String value;
  final bool warn;

  const _Kv(this.label, this.value, {this.warn = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppTheme.textMedium),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: warn ? AppTheme.danger : AppTheme.textDark,
            ),
          ),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  final String text;
  final bool error;

  const _Banner({super.key, required this.text, required this.error});

  @override
  Widget build(BuildContext context) {
    final color = error ? const Color(0xFF9A6A00) : AppTheme.success;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
