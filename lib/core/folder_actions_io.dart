import 'dart:convert';
import 'dart:io';

bool get folderActionsSupported => Platform.isWindows;

Future<bool> openFolderImpl(String path) async {
  if (!Platform.isWindows || !Directory(path).existsSync()) return false;
  try {
    await Process.start('explorer.exe', [path]);
    return true;
  } catch (_) {
    return false;
  }
}

Future<String?> pickFolderImpl(String? initial) async {
  if (!Platform.isWindows) return null;
  // Yol parametre olarak değil ortam değişkeniyle verilir: tırnak/kaçış
  // sorunları ve komut enjeksiyonu olmaz.
  const script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms
$d = New-Object System.Windows.Forms.FolderBrowserDialog
$d.Description = 'Teklif Pro harici yedek klasörü'
$d.ShowNewFolderButton = $true
if ($env:TEKLIFPRO_PICK_INITIAL -and (Test-Path $env:TEKLIFPRO_PICK_INITIAL)) {
  $d.SelectedPath = $env:TEKLIFPRO_PICK_INITIAL
}
if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $d.SelectedPath }
''';
  try {
    final result = await Process.run(
      'powershell.exe',
      ['-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-Command', script],
      environment: {'TEKLIFPRO_PICK_INITIAL': initial ?? ''},
      stdoutEncoding: utf8,
    );
    final picked = (result.stdout as String).trim();
    return picked.isEmpty ? null : picked;
  } catch (_) {
    return null;
  }
}
