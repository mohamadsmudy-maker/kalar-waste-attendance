# build_windows.ps1 — دروستکردنی ئەپی Windows (بۆ ئەدمین لەسەر کۆمپیوتەر)
# پێویستە: Visual Studio 2022 (Community) بە «Desktop development with C++»
# بەکارهێنان:  powershell -ExecutionPolicy Bypass -File .\build_windows.ps1

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Test-Path "supabase_config.json")) {
    Write-Host "❌ فایلی supabase_config.json نییە." -ForegroundColor Red
    exit 1
}

Write-Host "📦 flutter pub get ..." -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "🔨 دروستکردنی ئەپی Windows (چەند خولەکێک دەخایەنێت) ..." -ForegroundColor Cyan
$bn = [int]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() / 60)
flutter build windows --release --dart-define-from-file=supabase_config.json --dart-define=APP_BUILD=$bn
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ دروست نەبوو. ئەگەر هەڵەی Visual Studio بوو: Visual Studio Installer ← Desktop development with C++ دابمەزرێنە." -ForegroundColor Red
    exit $LASTEXITCODE
}

$src = "build\windows\x64\runner\Release"
$out = "ghiyabat-admin-windows"
if (Test-Path $out) {
    # ئەگەر ئەپە کۆنەکە کراوەیە، فایلەکانی قفڵن: سەرەتا دایدەخەین
    $running = Get-Process -Name "kalar_waste_attendance" -ErrorAction SilentlyContinue
    if ($running) {
        Write-Host "⏹ ئەپە کۆنەکە کراوەیە؛ دادەخرێت ..." -ForegroundColor Yellow
        $running | Stop-Process -Force
        Start-Sleep -Seconds 2
    }
    try {
        Remove-Item $out -Recurse -Force -ErrorAction Stop
    } catch {
        # هێشتا فایلێک قفڵە (ئەپە کۆنەکە یان پەنجەرەیەکی Explorer): وەشانی نوێ لە فۆڵدەرێکی تر دادەنرێت
        $out = "$out-" + (Get-Date -Format "yyyyMMdd-HHmm")
        Write-Host "⚠️ فۆڵدەرە کۆنەکە قفڵە؛ وەشانی نوێ لە $out دادەنرێت." -ForegroundColor Yellow
        Write-Host "   دواتر کە ئەپە کۆنەکە داخرا، دەتوانیت فۆڵدەرە کۆنەکە بسڕیتەوە." -ForegroundColor Yellow
    }
}
Copy-Item $src $out -Recurse
Compress-Archive -Path "$out\*" -DestinationPath "$out.zip" -Force

Write-Host ""
Write-Host "✅ تەواو:" -ForegroundColor Green
Write-Host "   فۆڵدەر: $out  ←  kalar_waste_attendance.exe بکەرەوە"
Write-Host "   zip:     $out.zip  ←  بۆ کۆمپیوتەرێکی تر"
explorer.exe "$((Resolve-Path $out).Path)"
