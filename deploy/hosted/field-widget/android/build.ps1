# Local installation build. Uses the development key already managed by Android SDK.
param([string]$Sdk="$HOME\AppData\Local\Android\Sdk", [string]$Key="$HOME\.android\debug.keystore")
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
 $tools="$Sdk\build-tools\36.0.0"
 $platform="$Sdk\platforms\android-36\android.jar"
 $out=Join-Path $PSScriptRoot 'out'
 $res=Join-Path $out 'res'
 foreach($p in "$out\gen","$out\classes","$out\dex","$res\drawable-nodpi"){[IO.Directory]::CreateDirectory($p)|Out-Null}
 Copy-Item -Recurse -Path 'res\*' -Destination $res -Force
 $map=@{'servis-ac'='visit';'fis-cek'='photo';'teklif-ac'='quote'}
 foreach($k in $map.Keys){Copy-Item "..\$k-192.png" "$res\drawable-nodpi\$($map[$k]).png"}
 Copy-Item "..\hizli-saha-192.png" "$res\drawable-nodpi\launcher.png"
 function Invoke-FieldBuildTool($exe) {
   & $exe @args
   if ($LASTEXITCODE -ne 0){throw "$exe failed"}
 }
 Invoke-FieldBuildTool "$tools\aapt2.exe" compile --dir $res -o "$out\resources.zip"
 Invoke-FieldBuildTool "$tools\aapt2.exe" link --manifest AndroidManifest.xml -I $platform --java "$out\gen" -o "$out\base.apk" "$out\resources.zip"
 Invoke-FieldBuildTool javac -encoding UTF-8 -source 8 -target 8 -bootclasspath "$platform;$tools\core-lambda-stubs.jar" -d "$out\classes" "$out\gen\com\gudeteknoloji\saha\R.java" FieldWidget.java Setup.java
 Invoke-FieldBuildTool jar cf "$out\classes.jar" -C "$out\classes" .
 Invoke-FieldBuildTool "$tools\d8.bat" --lib $platform --min-api 26 --output "$out\dex" "$out\classes.jar"
 Invoke-FieldBuildTool jar uf "$out\base.apk" -C "$out\dex" classes.dex
 Invoke-FieldBuildTool "$tools\zipalign.exe" -f 4 "$out\base.apk" "$out\aligned.apk"
 Invoke-FieldBuildTool "$tools\apksigner.bat" sign --ks $Key --ks-key-alias androiddebugkey --ks-pass pass:android --key-pass pass:android --out "$out\GudeSaha.apk" "$out\aligned.apk"
 Invoke-FieldBuildTool "$tools\apksigner.bat" verify --verbose "$out\GudeSaha.apk"
}finally{ Pop-Location }
