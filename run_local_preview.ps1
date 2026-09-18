$ErrorActionPreference = "Stop"

function Get-AvailablePort {
    param([int]$startPort)
    $port = $startPort
    while ($port -lt ($startPort + 100)) {
        $tcp = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $port)
        try {
            $tcp.Start()
            $tcp.Stop()
            return $port
        } catch {
            $port++
        }
    }
    throw "Uygun bos port bulunamadi (Baslangic: $startPort)"
}

$root = $PSScriptRoot
if (-not $root) {
    $root = (Get-Location).Path
}

$backendDir = Join-Path $root "backend"
$uvicornExe = Join-Path $backendDir ".venv\Scripts\uvicorn.exe"
$pythonExe = Join-Path $backendDir ".venv\Scripts\python.exe"
$dbPath = (Resolve-Path (Join-Path $backendDir "dev_teklif_pro.db")).Path

if (-not (Test-Path $dbPath -PathType Leaf)) {
    Write-Error "Kanonik DB bulunamadi: $dbPath"
    exit 1
}

# Stray DB kontrolü (Kanonik dev_teklif_pro.db dışında kök ve backend'de başka db var mı?)
$strayDbs = Get-ChildItem -Path $root -Recurse -Filter "*.db" -File | Where-Object { $_.FullName -ne $dbPath }
if ($strayDbs) {
    Write-Warning "Beklenmeyen DB dosyalari tespit edildi: $($strayDbs.FullName -join ', ')"
}

# 1. Doğrudan DB kontrolü (Salt-okunur URI ile bağlanır, asla yeni dosya oluşturmaz)
$pyScript = "import sys, os, sqlite3; path = os.path.abspath(sys.argv[1]); assert os.path.isfile(path), f'DB yok: {path}'; con = sqlite3.connect(f'file:{path}?mode=ro', uri=True); cur = con.cursor(); cur.execute('SELECT count(*) FROM products WHERE is_active = 1'); print(cur.fetchone()[0]); con.close()"
$dbCount = & $pythonExe -c $pyScript $dbPath
Write-Host "[KONTROL] dev_teklif_pro.db dogrudan aktif urun sayisi: $dbCount" -ForegroundColor Green

# 2. Port belirleme (doluysa sonraki boş porta geçer, asla yabancı süreci öldürmez)
$backendPort = Get-AvailablePort 8055
$webPort = Get-AvailablePort 5055
$apiBaseUrl = "http://127.0.0.1:$backendPort/api/v1"

Write-Host "[1/3] Yerel FastAPI backend baslatiliyor (Port: $backendPort)..." -ForegroundColor Cyan
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $uvicornExe
$psi.Arguments = "app.main:app --host 127.0.0.1 --port $backendPort"
$psi.WorkingDirectory = $backendDir
$psi.EnvironmentVariables["DATABASE_URL"] = "sqlite+aiosqlite:///dev_teklif_pro.db"
$psi.UseShellExecute = $false
$psi.CreateNoWindow = $true

$backendProcess = $null
try {
    $backendProcess = [System.Diagnostics.Process]::Start($psi)

    # Health check döngüsü
    $ready = $false
    $healthUrl = "$apiBaseUrl/health"
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Milliseconds 500
        try {
            $resp = Invoke-RestMethod -Uri $healthUrl -TimeoutSec 1 -ErrorAction SilentlyContinue
            if ($resp.status -eq "ok") {
                $ready = $true
                break
            }
        } catch {}
    }

    if (-not $ready) {
        Write-Error "Backend $healthUrl adresinde hazir olamadi."
        exit 1
    }
    Write-Host "[1/3] Backend basariyla calisiyor ($healthUrl)." -ForegroundColor Green

    # 3. API sayfalama ile 648 ürün doğrulama
    Write-Host "[2/3] API uzerinden urun sayimi ve dogrulamasi yapiliyor..." -ForegroundColor Cyan
    $apiCount = 0
    $skip = 0
    $limit = 100
    while ($true) {
        $fetchUrl = "$apiBaseUrl/products?skip=$skip&limit=$limit"
        $items = Invoke-RestMethod -Uri $fetchUrl
        if (-not $items -or $items.Count -eq 0) {
            break
        }
        $apiCount += $items.Count
        if ($items.Count -lt $limit) {
            break
        }
        $skip += $limit
    }

    Write-Host "[2/3] API dogrulandi: Toplam $apiCount aktif urun listelendi." -ForegroundColor Green
    if ($apiCount -ne [int]$dbCount) {
        Write-Warning "DIKKAT: API urun sayisi ($apiCount) DB urun sayisi ($dbCount) ile eslesmiyor!"
    }

    # 4. Flutter Web uygulamasını SPA sunucusu ile başlatma
    $buildDir = Join-Path $root "build\web"
    $mainJs = Join-Path $buildDir "main.dart.js"
    if (-not (Test-Path $mainJs)) {
        Write-Host "[3/3] Flutter Web derlemesi bulunamadi, derleniyor..." -ForegroundColor Cyan
        & flutter build web --dart-define="API_BASE_URL=$apiBaseUrl" --base-href=/
        if ($LASTEXITCODE -ne 0) {
            throw "Flutter Web derlemesi basarisiz oldu."
        }
    }

    $previewUrl = "http://127.0.0.1:$webPort/"
    Write-Host "[3/3] Flutter Web istemcisi aciliyor (Port: $webPort)..." -ForegroundColor Cyan
    Write-Host "Hedef API: $apiBaseUrl (Production baglantisi YOK)" -ForegroundColor Yellow
    Write-Host "Kullanici Onizleme URL: $previewUrl" -ForegroundColor Green

    # Kullanıcının tarayıcısında aç
    try {
        Start-Process $previewUrl
    } catch {
        Write-Host "Tarayici otomatik acilamadi, lütfen su adrese gidin: $previewUrl" -ForegroundColor Yellow
    }

    # SPA web sunucusunu çalıştır
    $serveScript = Join-Path $backendDir "tools\serve_web.py"
    & $pythonExe $serveScript --port $webPort --dir $buildDir


} finally {
    if ($backendProcess -and -not $backendProcess.HasExited) {
        Write-Host "Yerel backend sureci kapatiliyor..." -ForegroundColor Gray
        $backendProcess.Kill()
    }
}
