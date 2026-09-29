# Teklif Pro release derlemesi (TP-019L)
#
# Günlük kullanım debug derlemesiyle yapılmaz. Bu betik release Windows
# uygulamasını yerel sunucuya (127.0.0.1:8055) bağlı olarak derler; adres
# dart-define ile verildiği için kaynak koddaki varsayılan adresten bağımsızdır.
#
#   launcher\build_release.ps1              -> derle
#   launcher\build_release.ps1 -Shortcut    -> derle + masaüstüne "Teklif Pro" kısayolu

param([switch]$Shortcut)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

flutter build windows --release --dart-define=API_BASE_URL=http://127.0.0.1:8055/api/v1
if ($LASTEXITCODE -ne 0) { throw "flutter build windows başarısız (kod $LASTEXITCODE)" }

$exe = Join-Path $Root 'build\windows\x64\runner\Release\teklif_pro.exe'
Write-Host "Release hazır: $exe"

if ($Shortcut) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    $link = Join-Path $desktop 'Teklif Pro.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $s = $shell.CreateShortcut($link)
    $s.TargetPath = Join-Path $Root 'TeklifPro.bat'
    $s.WorkingDirectory = $Root
    $s.IconLocation = "$exe,0"
    $s.WindowStyle = 7
    $s.Save()
    Write-Host "Kısayol: $link"
}
