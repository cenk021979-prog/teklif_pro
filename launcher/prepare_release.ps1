# Teklif Pro release hazırlığı (TP-020G/H)
#
# Kod değiştikten sonra geliştirici bunu BİR KEZ çalıştırır; günlük kullanım
# yine yalnız TeklifPro.bat'tır. Her açılışta derleme yapılmaz.
#
#   launcher\prepare_release.ps1              -> kontrol + test + release derleme
#   launcher\prepare_release.ps1 -Shortcut    -> + masaüstü "Teklif Pro" kısayolu
#   launcher\prepare_release.ps1 -SkipChecks  -> analiz/testleri atla (acil durum)
#
# Push, deploy, working tree temizliği YOK. Kirli working tree ile derleme
# engellenmez ama sürüm bilgisine "dirty" yazılır.

param(
    [switch]$Shortcut,
    [switch]$SkipChecks
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
$Python = Join-Path $Root 'backend\.venv\Scripts\python.exe'
$ReleaseDir = Join-Path $Root 'build\windows\x64\runner\Release'
$Exe = Join-Path $ReleaseDir 'teklif_pro.exe'
$ApiBase = 'http://127.0.0.1:8055/api/v1'

function Step([string]$Text) { Write-Host "`n== $Text" -ForegroundColor Cyan }
function Fail([string]$Text) { Write-Host "HATA: $Text" -ForegroundColor Red; exit 1 }

# ---------------------------------------------------------------- 1. repo durumu
Step 'Repo durumu'
$commit = (git rev-parse --short HEAD).Trim()
$commitFull = (git rev-parse HEAD).Trim()
$branch = (git rev-parse --abbrev-ref HEAD).Trim()
$tracked = @(git status --porcelain --untracked-files=no)
$untracked = @(git ls-files --others --exclude-standard)
$dirty = $tracked.Count -gt 0
Write-Host "HEAD: $commit ($branch)"
Write-Host "Değişmiş tracked dosya: $($tracked.Count)   Untracked: $($untracked.Count)"
if ($dirty) {
    Write-Host 'UYARI: working tree kirli; bu derleme "dirty" olarak işaretlenecek (temiz HEAD derlemesi değil).' -ForegroundColor Yellow
}

$versionLine = Select-String -Path (Join-Path $Root 'pubspec.yaml') -Pattern '^version:\s*(.+)$' | Select-Object -First 1
$version = if ($versionLine) { $versionLine.Matches[0].Groups[1].Value.Trim() } else { '0.0.0' }
$buildDate = Get-Date -Format 'yyyy-MM-dd HH:mm'
Write-Host "Sürüm: $version   Derleme: $buildDate"

# ---------------------------------------------------------------- 2-3. kontrol
if (-not $SkipChecks) {
    Step 'flutter analyze'
    flutter analyze
    if ($LASTEXITCODE -ne 0) { Fail 'flutter analyze sorun buldu; derleme yapılmadı.' }

    Step 'Hedefli Flutter testleri'
    flutter test `
        test/router_redirect_test.dart `
        test/widgets/navigation_standard_test.dart `
        test/widgets/form_guards_test.dart `
        test/widgets/server_gate_test.dart `
        test/widgets/system_status_screen_test.dart `
        test/widgets/visit_form_flow_test.dart `
        test/services/visit_final_total_test.dart `
        test/services/quote_pdf_layout_test.dart
    if ($LASTEXITCODE -ne 0) { Fail 'Flutter testleri geçmedi; derleme yapılmadı.' }

    Step 'Hedefli backend testleri'
    Push-Location (Join-Path $Root 'backend')
    & $Python -m pytest -q -p no:cacheprovider `
        tests/test_health.py tests/test_service_final_total.py `
        tests/test_backup_tool.py tests/test_external_backup.py
    $code = $LASTEXITCODE
    Pop-Location
    if ($code -ne 0) { Fail 'Backend testleri geçmedi; derleme yapılmadı.' }
} else {
    Write-Host 'Kontroller atlandı (-SkipChecks).' -ForegroundColor Yellow
}

# ---------------------------------------------------------------- 4. derleme
Step 'Windows release derlemesi'
$dirtyFlag = if ($dirty) { 'true' } else { 'false' }
flutter build windows --release `
    "--dart-define=API_BASE_URL=$ApiBase" `
    "--dart-define=APP_VERSION=$version" `
    "--dart-define=BUILD_COMMIT=$commit" `
    "--dart-define=BUILD_DATE=$buildDate" `
    "--dart-define=BUILD_DIRTY=$dirtyFlag"
if ($LASTEXITCODE -ne 0) { Fail "flutter build windows başarısız (kod $LASTEXITCODE)" }

# ---------------------------------------------------------------- 5. build_info.json
$info = [ordered]@{
    app = 'TeklifPro'
    version = $version
    commit = $commit
    commit_full = $commitFull
    branch = $branch
    dirty = $dirty
    build_date = $buildDate
    mode = 'release'
    api_base_url = $ApiBase
    machine = $env:COMPUTERNAME
}
$infoPath = Join-Path $ReleaseDir 'build_info.json'
[System.IO.File]::WriteAllText($infoPath, ($info | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
Write-Host "build_info.json: $infoPath"

# ---------------------------------------------------------------- 6. başlatıcı doğrulama
Step 'Başlatıcı doğrulama'
$problems = @()
foreach ($f in @('TeklifPro.bat', 'launcher\teklif_pro_launcher.ps1', 'backend\tools\backup.py')) {
    if (-not (Test-Path (Join-Path $Root $f))) { $problems += "$f yok" }
}
if (-not (Test-Path $Exe)) { $problems += 'Release exe yok' }
if (-not (Test-Path $Python)) { $problems += 'backend\.venv Python yok' }
$tokens = $null; $parseErrors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile(
    (Join-Path $Root 'launcher\teklif_pro_launcher.ps1'), [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count -gt 0) { $problems += "Başlatıcı betiği sözdizimi hatası: $($parseErrors[0].Message)" }
if ($problems.Count -gt 0) { Fail ($problems -join '; ') }
Write-Host 'TeklifPro.bat, başlatıcı, yedek aracı, exe ve Python ortamı yerinde.'

# ---------------------------------------------------------------- 7. kısayol
if ($Shortcut) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    $link = Join-Path $desktop 'Teklif Pro.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $s = $shell.CreateShortcut($link)
    $s.TargetPath = Join-Path $Root 'TeklifPro.bat'
    $s.WorkingDirectory = $Root
    $s.IconLocation = "$Exe,0"
    $s.WindowStyle = 7
    $s.Save()
    Write-Host "Kısayol: $link"
}

$tag = if ($dirty) { "$commit (dirty)" } else { $commit }
Write-Host "`nHAZIR: Teklif Pro $version · $tag · $buildDate" -ForegroundColor Green
Write-Host 'Günlük kullanım: TeklifPro.bat'
