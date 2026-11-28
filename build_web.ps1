# build_web.ps1 — وەشانی وێب (بۆ ئەدمین لە هەر کۆمپیوتەرێک بە وێبگەڕ)
# بەکارهێنان:  .\build_web.ps1
# ئەنجام: فۆڵدەری build\web — ئەمە بارکە بۆ Netlify / Cloudflare Pages / Firebase Hosting

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Test-Path "supabase_config.json")) {
    Write-Host "❌ فایلی supabase_config.json نییە." -ForegroundColor Red
    exit 1
}

Write-Host "📦 flutter pub get ..." -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$bn = [int]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() / 60)
Write-Host "🔨 دروستکردنی وەشانی وێب $bn ..." -ForegroundColor Cyan
flutter build web --release --dart-define-from-file=supabase_config.json --dart-define=APP_BUILD=$bn
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# بۆ ئاسانی بارکردن: فایلێکی zip
$zip = "zhingaparezi-kalar-web.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path "build\web\*" -DestinationPath $zip
Write-Host ""
Write-Host "✅ تەواو: فۆڵدەری build\web و فایلی $zip" -ForegroundColor Green
Write-Host "   بۆ تاقیکردنەوە لەسەر ئەم کۆمپیوتەرە:  cd build\web ; python -m http.server 8080  ← پاشان http://localhost:8080"
Write-Host "   بۆ بڵاوکردنەوە: فۆڵدەری build\web ڕابکێشە بۆ app.netlify.com/drop"
