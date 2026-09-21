import 'dart:io';
import 'selected_file.dart';

Future<SelectedFile?> pickFileImpl({String accept = '.xlsx'}) async {
  try {
    if (Platform.isWindows) {
      final script =
          "[System.Reflection.Assembly]::LoadWithPartialName('System.Windows.Forms') | Out-Null; "
          "\$dlg = New-Object System.Windows.Forms.OpenFileDialog; "
          "\$dlg.Filter = 'Excel Dosyalari (*.xlsx)|*.xlsx|Tum Dosyalar (*.*)|*.*'; "
          "\$dlg.Title = 'Urun Excel Dosyasi Sec'; "
          "if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { "
          "  Write-Output \$dlg.FileName "
          "}";
      final res = await Process.run('powershell', ['-NoProfile', '-Command', script]);
      final out = (res.stdout as String).trim();
      if (out.isNotEmpty) {
        final file = File(out);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          final name = file.uri.pathSegments.isNotEmpty ? file.uri.pathSegments.last : 'katalog.xlsx';
          return SelectedFile(name: name, bytes: bytes, path: file.path);
        }
      }
    }
  } catch (_) {}
  return null;
}
