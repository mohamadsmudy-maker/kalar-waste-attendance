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

Write-Host "📦 flutter pub get ..." -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "🔨 دروستکردنی APK (چەند خولەکێک دەخایەنێت) ..." -ForegroundColor Cyan
flutter build apk --release --dart-define-from-file=supabase_config.json
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$apk = "build\app\outputs\flutter-apk\app-release.apk"
$out = "ghiyabat-karkaran.apk"
Copy-Item $apk $out -Force
Write-Host ""
Write-Host "✅ تەواو: $out" -ForegroundColor Green
Write-Host "   ئەم فایلە بە WhatsApp / Telegram بنێرە بۆ مۆبایلەکان و دایبمەزرێنن."
explorer.exe /select,"$((Resolve-Path $out).Path)"
