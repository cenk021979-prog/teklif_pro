$ErrorActionPreference = "Stop"

$root = $PSScriptRoot
if (-not $root) {
    $root = (Get-Location).Path
}

Set-Location $root
$apiBaseUrl = "http://127.0.0.1:8055/api/v1"

Write-Host "Building Flutter Web for Local Preview (API: $apiBaseUrl)..." -ForegroundColor Cyan
& flutter build web --dart-define="API_BASE_URL=$apiBaseUrl" --base-href=/

if ($LASTEXITCODE -eq 0) {
    Write-Host "Flutter Web build completed successfully!" -ForegroundColor Green
} else {
    Write-Error "Flutter Web build failed with exit code $LASTEXITCODE"
}
