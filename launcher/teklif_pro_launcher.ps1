# Teklif Pro başlatıcı (TP-019L)
#
# TeklifPro.bat bu betiği gizli pencerede çalıştırır:
#   1. Sunucu zaten ayaktaysa ona bağlanır (yeniden başlatmaz).
#   2. Değilse: günlük yedek -> veritabanı güncellemesi (alembic) -> sunucu
#      (uvicorn, gizli) -> /health bekler.
#   3. Release Windows uygulamasını açar; uygulama kapanınca yalnız kendi
#      başlattığı sunucuyu durdurur.
#   Merkezi sürümde (build_info.json server_mode=central) 1-2 atlanır: sunucu
#   https://teklifpro.gudeteknoloji.com.tr'dedir, burada yalnız uygulama açılır.
# Hata olursa "Sunucu başlatılamadı" kutusu kayıt dosyasının yolunu gösterir.
#
#   TeklifPro.bat          -> normal açılış
#   TeklifPro.bat -Stop    -> sunucuyu ve uygulamayı kapatır
#   TeklifPro.bat -NoApp   -> yalnız sunucu (geliştirme / web önizleme)
#   -Quiet                 -> hata kutusu göstermez, yalnız kayda yazar (otomatik test)

param(
    [switch]$Stop,
    [switch]$NoApp,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Backend = Join-Path $Root 'backend'
$Python = Join-Path $Backend '.venv\Scripts\python.exe'
$Port = 8055
$HealthUrl = "http://127.0.0.1:$Port/api/v1/health"
$App = Join-Path $Root 'build\windows\x64\runner\Release\teklif_pro.exe'
$LogDir = Join-Path $Root 'logs'
$LauncherLog = Join-Path $LogDir 'launcher.log'
$OutLog = Join-Path $LogDir 'backend.out.log'
$ErrLog = Join-Path $LogDir 'backend.err.log'
$StartTimeoutSec = 40

New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function Write-Log([string]$Message) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -Path $LauncherLog -Value $line -Encoding UTF8
}

function Show-Error([string]$Title, [string]$Text) {
    Write-Log "HATA: $Title - $Text"
    if ($Quiet) { return }
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show(
        $Text, $Title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error)
}

function Test-Health {
    try {
        $r = Invoke-WebRequest -UseBasicParsing -Uri $HealthUrl -TimeoutSec 2
        return ($r.StatusCode -eq 200)
    } catch {
        return $false
    }
}

function Get-PortOwner {
    $c = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($c) { return $c.OwningProcess }
    return $null
}

function Rotate-Log([string]$Path) {
    if ((Test-Path $Path) -and ((Get-Item $Path).Length -gt 5MB)) {
        Move-Item -Force -Path $Path -Destination "$Path.1"
    }
}

# Python adımını gizli çalıştırır; çıktı launcher kaydına eklenir.
function Invoke-PythonStep([string]$Name, [string[]]$Arguments) {
    $stepOut = Join-Path $LogDir "step.out.tmp"
    $stepErr = Join-Path $LogDir "step.err.tmp"
    $p = Start-Process -FilePath $Python -ArgumentList $Arguments -WorkingDirectory $Backend `
        -WindowStyle Hidden -Wait -PassThru `
        -RedirectStandardOutput $stepOut -RedirectStandardError $stepErr
    foreach ($f in @($stepOut, $stepErr)) {
        if (Test-Path $f) {
            $text = Get-Content -Path $f -Raw -Encoding UTF8
            if ($text) { Write-Log "[$Name] $($text.Trim())" }
            Remove-Item -Force $f
        }
    }
    return $p.ExitCode
}

# venv python.exe asıl yorumlayıcıyı alt süreç olarak açar; portu dinleyen
# süreç o alt süreçtir. Yalnız üst süreci durdurmak sunucuyu yetim bırakır.
function Stop-OwnServer($Process) {
    $owner = Get-PortOwner
    if ($owner) { Stop-Process -Id $owner -Force -ErrorAction SilentlyContinue }
    if ($Process -and -not $Process.HasExited) {
        Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue
    }
}

function Stop-TeklifPro {
    $owner = Get-PortOwner
    if ($owner) {
        Stop-Process -Id $owner -Force -ErrorAction SilentlyContinue
        Write-Log "Sunucu durduruldu (PID $owner)."
    }
    Get-Process -Name 'teklif_pro' -ErrorAction SilentlyContinue | Stop-Process -Force
}

if ($Stop) {
    Stop-TeklifPro
    exit 0
}

Write-Log '---- Teklif Pro başlatılıyor'
$buildInfo = Join-Path (Split-Path -Parent $App) 'build_info.json'
$centralApi = $null
if (Test-Path $buildInfo) {
    try {
        $bi = Get-Content -Path $buildInfo -Raw -Encoding UTF8 | ConvertFrom-Json
        $tag = if ($bi.dirty) { "$($bi.commit) (dirty)" } else { $bi.commit }
        Write-Log "Uygulama derlemesi: $($bi.version) · $tag · $($bi.build_date)"
        if ($bi.server_mode -eq 'central') { $centralApi = $bi.api_base_url }
    } catch { Write-Log 'build_info.json okunamadı.' }
}
$server = $null

if ($centralApi) {
    # Merkezi sunucu: bu bilgisayarda yedek, migration ve sunucu yok. Bağlantı
    # yoksa uygulamanın kendi "Sunucuya ulaşılamıyor" ekranı yeniden dener.
    Write-Log "Merkezi sunucu: $centralApi (yerel sunucu başlatılmadı)."
} elseif (Test-Health) {
    Write-Log 'Sunucu zaten çalışıyor; yeniden başlatılmadı.'
} else {
    $owner = Get-PortOwner
    if ($owner) {
        Show-Error 'Teklif Pro - Sunucu başlatılamadı' ("$Port portu başka bir program tarafından kullanılıyor (PID $owner) " +
            "ama Teklif Pro sunucusu yanıt vermiyor.`n`nBilgisayarı yeniden başlatın ya da bu programı kapatın.`n`nKayıt: $LauncherLog")
        exit 1
    }
    if (-not (Test-Path $Python)) {
        Show-Error 'Teklif Pro - Sunucu başlatılamadı' "Python ortamı bulunamadı:`n$Python"
        exit 1
    }

    # Günlük yedek; başarısızsa veritabanı güncellemesi yapılmaz.
    $backupArgs = @('tools\backup.py', 'run')
    if ($env:TEKLIFPRO_PHOTO_DIR) { $backupArgs += @('--photos', $env:TEKLIFPRO_PHOTO_DIR) }
    $backupCode = Invoke-PythonStep 'yedek' $backupArgs
    if ($backupCode -eq 3) {
        # Veritabanı yok ya da ayar yanlış: sunucu açılırsa boş veritabanı yaratır.
        Show-Error 'Teklif Pro - Sunucu başlatılamadı' ("Veritabanı bulunamadı ya da ayarı hatalı.`n" +
            "Beklenen: $(Join-Path $Backend 'dev_teklif_pro.db')`n`nYedekler: $(Join-Path $Root 'backups\auto')`n" +
            "Geri yükleme: docs\operations\backup_and_restore.md`n`nKayıt: $LauncherLog")
        exit 1
    }
    $backupOk = ($backupCode -eq 0)
    if ($backupOk) {
        if ((Invoke-PythonStep 'alembic' @('-m', 'alembic', 'upgrade', 'head')) -ne 0) {
            Show-Error 'Teklif Pro - Sunucu başlatılamadı' "Veritabanı güncellemesi başarısız oldu.`n`nKayıt: $LauncherLog`n`nYedekler: $(Join-Path $Root 'backups\auto')"
            exit 1
        }
    } else {
        Write-Log 'UYARI: yedek alınamadı; veritabanı güncellemesi atlandı.'
    }

    Rotate-Log $OutLog
    Rotate-Log $ErrLog
    $server = Start-Process -FilePath $Python `
        -ArgumentList @('-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', "$Port") `
        -WorkingDirectory $Backend -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $OutLog -RedirectStandardError $ErrLog
    Write-Log "Sunucu başlatıldı (PID $($server.Id)); /health bekleniyor."

    $deadline = (Get-Date).AddSeconds($StartTimeoutSec)
    $healthy = $false
    while ((Get-Date) -lt $deadline) {
        if ($server.HasExited) { break }
        if (Test-Health) { $healthy = $true; break }
        Start-Sleep -Milliseconds 500
    }
    if (-not $healthy) {
        Stop-OwnServer $server
        Show-Error 'Teklif Pro - Sunucu başlatılamadı' ("Sunucu başlatılamadı.`n`nAyrıntı için kayıt dosyası:`n$ErrLog")
        exit 1
    }
    Write-Log 'Sunucu hazır.'
}

if ($NoApp) { exit 0 }

if (-not (Test-Path $App)) {
    Show-Error 'Teklif Pro' ("Release derlemesi bulunamadı:`n$App`n`n" +
        "Derlemek için PowerShell'de: launcher\build_release.ps1")
    if ($server) { Stop-OwnServer $server }
    exit 1
}

$appProcess = Start-Process -FilePath $App -WorkingDirectory (Split-Path -Parent $App) -PassThru
Write-Log "Uygulama açıldı (PID $($appProcess.Id))."
$appProcess.WaitForExit()

if ($server) {
    Stop-OwnServer $server
    Write-Log 'Uygulama kapandı; bu başlatıcının açtığı sunucu durduruldu.'
}
