# make_signing_key.ps1 — دروستکردنی کلیلی واژۆی APK (یەکجار) — Windows PowerShell
# بەکارهێنان:  .\make_signing_key.ps1
# ئەگەر Windows ڕێگەی نەدا:  powershell -ExecutionPolicy Bypass -File .\make_signing_key.ps1
# کلیلەکە و پاسۆردەکە تەنها لەسەر کۆمپیوتەرەکەی خۆت دەمێننەوە، و لە git ـدا نین.
# کلیلێکی پێشوو هەرگیز بەسەردا ناکرێت.

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$android = Join-Path $PSScriptRoot "android"
$jks = Join-Path $android "kalar-release.jks"
$props = Join-Path $android "key.properties"

function Stop-WithError($message) {
    Write-Host "❌ $message" -ForegroundColor Red
    exit 1
}
function Read-Password($prompt) {
    $secure = Read-Host $prompt -AsSecureString
    return (New-Object System.Net.NetworkCredential('', $secure)).Password
}

if (Test-Path $props) {
    $line = Get-Content $props | Where-Object { $_ -match '^\s*storeFile\s*=' } | Select-Object -First 1
    $file = if ($line) { ($line -split '=', 2)[1].Trim() } else { "" }
    $full = if ([IO.Path]::IsPathRooted($file)) { $file } else { Join-Path $android $file }
    if (-not $file -or -not (Test-Path $full -PathType Leaf)) {
        Stop-WithError "android\key.properties هەیە بەڵام فایلی کلیلەکە ($file) نییە. لە کۆپی پاراستنەکەت بیگەڕێنەوە."
    }
    Write-Host "✅ کلیلی واژۆ پێشتر دانراوە — هیچ شتێک ناگۆڕم." -ForegroundColor Green
    exit 0
}

# keytool: لەگەڵ Android Studio دێت
$candidates = @()
if ($env:ProgramFiles) { $candidates += Join-Path $env:ProgramFiles "Android\Android Studio\jbr\bin\keytool.exe" }
if ($env:LOCALAPPDATA) { $candidates += Join-Path $env:LOCALAPPDATA "Programs\Android Studio\jbr\bin\keytool.exe" }
if ($env:JAVA_HOME) { $candidates += Join-Path $env:JAVA_HOME "bin\keytool.exe" }
$keytool = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $keytool) { $keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source }
if (-not $keytool) { Stop-WithError "keytool نەدۆزرایەوە. Android Studio دابمەزرێنە و دووبارە هەوڵ بدە." }

# پاسۆرد: key.properties تەنها نووسەی ئینگلیزی بە دروستی دەخوێنێتەوە، و \ تێکی دەدات
$allowed = '^[\x21-\x5B\x5D-\x7E]+$'
$existing = Test-Path $jks
if ($existing) {
    Write-Host "ℹ️ android\kalar-release.jks هەیە — تەنها key.properties دروست دەکەم." -ForegroundColor Yellow
    $pass = Read-Password "پاسۆردی ئەو کلیلە"
    if ($pass -cnotmatch $allowed) { Stop-WithError "پاسۆردەکە نووسەی تایبەتی تێدایە؛ key.properties بە دەست بنووسە (بڕوانە README)." }
} else {
    Write-Host "🔑 پاسۆردێک هەڵبژێرە: لانی کەم ٨ پیت یان ژمارەی ئینگلیزی. لە بیری مەکە!" -ForegroundColor Cyan
    $pass = Read-Password "پاسۆرد"
    if ($pass.Length -lt 8 -or $pass -cnotmatch $allowed) {
        Stop-WithError "پاسۆرد دەبێت لانی کەم ٨ نووسەی ئینگلیزی بێت، بێ بۆشایی و \."
    }
    if ((Read-Password "دووبارە پاسۆرد") -cne $pass) { Stop-WithError "دوو پاسۆردەکە وەک یەک نین. دووبارە هەوڵ بدە." }
}

# پاسۆرد بە گۆڕاوی ژینگە دەدرێت بە keytool، نەک لە هێڵی فەرماندا
$env:KALAR_KS_PASS = $pass
try {
    if (-not $existing) {
        $ktArgs = @('-genkeypair', '-keystore', $jks, '-alias', 'kalar', '-keyalg', 'RSA', '-keysize', '2048',
            '-validity', '10000', '-dname', 'CN=Kalar Waste, C=IQ',
            '-storepass:env', 'KALAR_KS_PASS', '-keypass:env', 'KALAR_KS_PASS')
        & $keytool @ktArgs
        if ($LASTEXITCODE -ne 0) { Stop-WithError "دروستکردنی کلیلەکە سەرنەکەوت." }
    }
    $listArgs = @('-list', '-keystore', $jks, '-alias', 'kalar', '-storepass:env', 'KALAR_KS_PASS')
    & $keytool @listArgs | Out-Null
    if ($LASTEXITCODE -ne 0) { Stop-WithError "پاسۆردەکە هەڵەیە، یان ناوی کلیلەکە (alias) kalar نییە." }
} finally {
    Remove-Item Env:KALAR_KS_PASS -ErrorAction SilentlyContinue
}

$lines = [string[]]@("storeFile=kalar-release.jks", "storePassword=$pass", "keyAlias=kalar", "keyPassword=$pass")
[IO.File]::WriteAllLines($props, $lines, [Text.Encoding]::ASCII)

# کۆپی پاراستن لە دەرەوەی پڕۆژە
$backup = Join-Path (Join-Path $HOME "kalar-signing-backup") (Get-Date -Format "yyyyMMdd-HHmmss")
New-Item -ItemType Directory -Force -Path $backup | Out-Null
Copy-Item -LiteralPath $jks, $props -Destination $backup

Write-Host ""
Write-Host "✅ کلیلی واژۆ ئامادەیە." -ForegroundColor Green
Write-Host "📁 کۆپی پاراستن: $backup"
Write-Host "   ⚠️ ئەم فۆڵدەرە بۆ فلاش یان Drive ـی خۆت کۆپی بکە و بۆ کەسی مەنێرە."
Write-Host "   ئەگەر ون بێت، هیچ نوێکردنەوەیەک ناگاتە مۆبایلەکان."
Write-Host ""
Write-Host "📲 دواتر:  .\build_release.ps1" -ForegroundColor Cyan
Write-Host "   لەو مۆبایلانەی ئەپەکەیان هەیە: ئەپە کۆنەکە بسڕنەوە و APK ـی نوێ دابمەزرێنن،"
Write-Host "   پاشان سەرپەرشتیار «ڕێگە بدە بە مۆبایلی نوێ» دەکات."
