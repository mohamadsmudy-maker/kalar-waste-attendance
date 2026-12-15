# build_release.ps1 — دروستکردنی APK بۆ مۆبایلی چاودێر و کرێکاران (Windows PowerShell)
# بەکارهێنان:  .\build_release.ps1
# ئەگەر Windows ڕێگەی نەدا:  powershell -ExecutionPolicy Bypass -File .\build_release.ps1

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Test-Path "supabase_config.json")) {
    Write-Host "❌ فایلی supabase_config.json نییە." -ForegroundColor Red
    Write-Host "   supabase_config.example.json کۆپی بکە بە ناوی supabase_config.json و URL و کلیلی Supabase ـی تێدا بنووسە."
    exit 1
}
$cfg = Get-Content "supabase_config.json" -Raw | ConvertFrom-Json
if (-not $cfg.SUPABASE_URL -or $cfg.SUPABASE_URL -like "*xxxx*" -or -not $cfg.SUPABASE_ANON_KEY -or $cfg.SUPABASE_ANON_KEY -like "*ئێرە*") {
    Write-Host "❌ لە supabase_config.json ـدا URL یان کلیلەکە دانەنراوە." -ForegroundColor Red
    exit 1
}

# 🔔 ئاگادارکردنەوە: بێ google-services.json ئەپەکە دروست دەبێت بەڵام ئاگادارکردنەوە ناگات
if (-not (Test-Path "android\app\google-services.json")) {
    Write-Host "⚠️ android\app\google-services.json نییە: ئاگادارکردنەوە (Push) لەم APK ـەدا کار ناکات." -ForegroundColor Yellow
    $ans = Read-Host "   هەر بەردەوام بم؟ (y/n)"
    if ($ans -ne "y") { exit 1 }
}
# 🔑 کلیلی واژۆ: بێ ئەمە APK بە کلیلی debug واژۆ دەکرێت (دواتر نوێکردنەوە کێشە دروست دەکات)
if (-not (Test-Path "android\key.properties")) {
    Write-Host "⚠️ android\key.properties نییە: APK بە کلیلی debug واژۆ دەکرێت." -ForegroundColor Yellow
    Write-Host "   سەیری بەشی «🔑 کلیلی واژۆ» لە README بکە پێش ئەوەی APK بۆ کرێکاران بنێریت."
    $ans = Read-Host "   هەر بەردەوام بم؟ (y/n)"
    if ($ans -ne "y") { exit 1 }
}

Write-Host "📦 flutter pub get ..." -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# ژمارەی وەشان: خولەکەکان لە 1970 ـەوە — هەمیشە گەورەتر دەبێت، بۆیە ئەپەکان دەزانن وەشانی نوێ هەیە
$bn = [int]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() / 60)

Write-Host "🔨 دروستکردنی APK ـی وەشانی $bn (چەند خولەکێک دەخایەنێت) ..." -ForegroundColor Cyan
# split-per-abi: هەر جۆرە مۆبایلێک APK ـی بچووکتری خۆی (بۆ بارکردن لە Supabase کە تا ٥٠ MB وەردەگرێت)
# obfuscate: ناوی کلاس و فەنکشنەکانی Dart دەشارێتەوە (خوێندنەوەی کۆدی APK قورستر دەبێت).
# R8 ـی Android کوژاوەیە چونکە ML Kit تێکدەدات؛ ئەمە جێگرەوە سەلامەتەکەیەتی.
# symbols لە build\symbols دەمێنێتەوە بۆ خوێندنەوەی هەڵەکان — مەیسڕەوە.
flutter build apk --release --split-per-abi --build-number=$bn --dart-define-from-file=supabase_config.json --dart-define=APP_BUILD=$bn --obfuscate --split-debug-info=build\symbols\$bn
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$dir = "build\app\outputs\flutter-apk"
$apk = "$dir\app-arm64-v8a-release.apk"          # زۆربەی مۆبایلەکان (٦٤ بیت)
$apk32 = "$dir\app-armeabi-v7a-release.apk"      # مۆبایلی کۆن (٣٢ بیت)
$out = "ghiyabat-karkaran.apk"
$outBuild = "ghiyabat-karkaran-$bn.apk"
Get-ChildItem "ghiyabat-karkaran-*.apk" -ErrorAction SilentlyContinue | Remove-Item -Force
Copy-Item $apk $out -Force
Copy-Item $apk $outBuild -Force
if (Test-Path $apk32) { Copy-Item $apk32 "ghiyabat-karkaran-32bit.apk" -Force }
$mb = [math]::Round((Get-Item $out).Length / 1MB, 1)
Write-Host ""
Write-Host "✅ تەواو: $out  ($mb MB، وەشانی $bn)" -ForegroundColor Green
Write-Host "   📲 بۆ نوێکردنەوەی هەموو مۆبایلەکان: ئەپی ئەدمین ← کۆنترۆڵ ← «وەشانی نوێی ئەپ (APK)» ← $outBuild"
Write-Host "   یان ئەم فایلە بە WhatsApp / Telegram بنێرە (مۆبایلی کۆن: ghiyabat-karkaran-32bit.apk)."
# 📲 ئەگەر مۆبایلێک بە کێبڵی USB پەیوەست بێت، ڕاستەوخۆ لەسەری دادەمەزرێت
$adb = Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"
if (-not (Test-Path $adb)) { $adb = (Get-Command adb -ErrorAction SilentlyContinue).Source }
$phones = @()
if ($adb) { $phones = & $adb devices | Select-String "\tdevice$" }
if ($phones.Count -gt 0) {
    Write-Host ""
    Write-Host "📲 دامەزراندن لەسەر مۆبایلی پەیوەستکراو ..." -ForegroundColor Cyan
    & $adb install -r $out
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✅ لەسەر مۆبایلەکە دامەزرا. ئەپەکە بکەرەوە." -ForegroundColor Green
    } else {
        Write-Host "⚠️ دانەمەزرا. ئەپە کۆنەکە لە مۆبایلەکە بسڕەوە و دووبارە .\build_release.ps1 بکە." -ForegroundColor Yellow
    }
} else {
    Write-Host "   (یان مۆبایلەکە بە کێبڵی USB ببەستە بە کۆمپیوتەرەوە — USB debugging هەڵکراو — تا خۆکار دابمەزرێت)"
    explorer.exe /select,"$((Resolve-Path $out).Path)"
}
