# Eski ad (TP-019L). Asıl komut: launcher\prepare_release.ps1 (TP-020H).
#   launcher\build_release.ps1 [-Shortcut] [-SkipChecks]
& (Join-Path $PSScriptRoot 'prepare_release.ps1') @args
exit $LASTEXITCODE
