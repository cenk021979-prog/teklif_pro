# Teklif Pro — Build & Deploy Template Script (Guvenli Sablon)
# Kullanim: .\deploy.example.ps1 [-apk] [-web] [-ftp]
#
# GEREKSINIMLER:
# FTPS yuklemesi yapabilmek icin asagidaki ortam degiskenlerinin tanimli olmasi gerekir:
#   $env:TEKLIF_FTP_HOST
#   $env:TEKLIF_FTP_USERNAME
#   $env:TEKLIF_FTP_PASSWORD
#
# GUVENLIK KURALI:
# Baglanti yalnizca FTPS (FTP_TLS) uzerinden yapilir; veri kanali prot_p() ile sifrelenir.
# FTPS basarisiz olursa duz FTP baglantisina ASLA geri donulmez.
# Hicbir gercek sifre, host veya kullanici adini bu script dosyasina yazmayiniz.

param(
    [switch]$apk,
    [switch]$web,
    [switch]$ftp
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not $apk -and -not $web -and -not $ftp) {
    Write-Host "Kullanim: .\deploy.example.ps1 [-apk] [-web] [-ftp]" -ForegroundColor Yellow
    exit 0
}

# --- APK Build ---
if ($apk) {
    Write-Host "`n=== APK Build Baslatiliyor ===" -ForegroundColor Cyan
    flutter build apk --release
    Write-Host "APK hazir: build\app\outputs\flutter-apk\app-release.apk" -ForegroundColor Green
}

# --- Web Build ---
if ($web) {
    Write-Host "`n=== Web Build Baslatiliyor ===" -ForegroundColor Cyan
    flutter build web --release
    Write-Host "Web hazir: build\web" -ForegroundColor Green
}

# --- FTPS Upload ---
if ($ftp) {
    Write-Host "`n=== FTPS Upload Hazirligi ===" -ForegroundColor Cyan

    $missingVars = @()
    if ([string]::IsNullOrWhiteSpace($env:TEKLIF_FTP_HOST)) { $missingVars += "TEKLIF_FTP_HOST" }
    if ([string]::IsNullOrWhiteSpace($env:TEKLIF_FTP_USERNAME)) { $missingVars += "TEKLIF_FTP_USERNAME" }
    if ([string]::IsNullOrWhiteSpace($env:TEKLIF_FTP_PASSWORD)) { $missingVars += "TEKLIF_FTP_PASSWORD" }

    if ($missingVars.Count -gt 0) {
        $errList = $missingVars -join ", "
        Write-Error "FTPS yuklemesi icin zorunlu ortam degiskenleri eksik: $errList. Islem guvenli sekilde durduruldu."
        exit 1
    }

    if (-not (Test-Path "build\web")) {
        Write-Error "HATA: build\web dizini bulunamadi. Lutfen once -web ile build aliniz."
        exit 1
    }

    $pythonCmd = Join-Path $PSScriptRoot "backend\.venv\Scripts\python.exe"
    if (-not (Test-Path $pythonCmd)) {
        $pythonCmd = "python"
    }

    Write-Host "Gerekli ortam degiskenleri dogrulandi. Guvenli FTPS upload baslatiliyor..." -ForegroundColor Cyan

    $pyCode = @(
        "import ftplib, pathlib, sys, os",
        "HOST = os.environ.get('TEKLIF_FTP_HOST') ",
        "USER = os.environ.get('TEKLIF_FTP_USERNAME') ",
        "PASS = os.environ.get('TEKLIF_FTP_PASSWORD') ",
        "LOCAL = pathlib.Path('build/web') ",
        "REMOTE = 'httpdocs' ",
        "if not HOST or not USER or not PASS:",
        "    print('HATA: Zorunlu ortam degiskenleri eksik.', file=sys.stderr)",
        "    sys.exit(1)",
        "if not LOCAL.exists():",
        "    print('HATA: build/web bulunamadi.', file=sys.stderr)",
        "    sys.exit(1)",
        "def upload_dir(ftps, local, remote):",
        "    try:",
        "        ftps.mkd(remote)",
        "    except ftplib.error_perm:",
        "        pass",
        "    for item in local.iterdir():",
        "        r = f'{remote}/{item.name}'",
        "        if item.is_dir():",
        "            upload_dir(ftps, item, r)",
        "        else:",
        "            with open(item, 'rb') as f:",
        "                ftps.storbinary(f'STOR {r}', f)",
        "try:",
        "    ftps = ftplib.FTP_TLS(HOST.strip())",
        "    ftps.login(USER.strip(), PASS.strip())",
        "    ftps.prot_p()",
        "    ftps.encoding = 'utf-8'",
        "    upload_dir(ftps, LOCAL, REMOTE)",
        "    ftps.quit()",
        "    print('FTPS upload basariyla tamamlandi.')",
        "except Exception as e:",
        "    print(f'FTPS upload basarisiz oldu: {type(e).__name__}. Guvenlik nedeniyle duz FTP baglantisina geri donulmez.', file=sys.stderr)",
        "    sys.exit(1)"
    ) -join "`n"

    $pyCode | & $pythonCmd -
    if ($LASTEXITCODE -ne 0) {
        Write-Error "FTPS upload basarisiz oldu."
        exit $LASTEXITCODE
    }
}

Write-Host "`nIslem tamamlandi!" -ForegroundColor Green
