@echo off
rem Teklif Pro: yedek -> sunucu -> uygulama (bkz. launcher\teklif_pro_launcher.ps1)
rem Kapatmak icin: TeklifPro.bat -Stop
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0launcher\teklif_pro_launcher.ps1" %*
