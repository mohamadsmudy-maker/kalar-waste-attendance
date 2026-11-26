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
