# setup_github.ps1 — یەکجار: یەدەگی شەوانە و بیلدی خۆکار لە GitHub چالاک دەکات (Windows PowerShell)
# بەکارهێنان:  .\setup_github.ps1
# ئەگەر Windows ڕێگەی نەدا:  powershell -ExecutionPolicy Bypass -File .\setup_github.ps1
#
# کلیلەکان لە فایلەکانی خۆتەوە دەخوێنێتەوە (supabase_config.json، کلیلی واژۆ، google-services.json) و وەک نهێنیی
# شفرەکراو لە ڕیپۆکەتدا لە GitHub دایاندەنێت. هیچ کلیلێک لەسەر شاشە نانووسرێت و ناچێتە git.
# دەتوانیت چەند جارێک بیکارێنیت: ئەوەی دانراوە نوێ دەبێتەوە، ئەوەی نییە پەڕێنراو دەبێت.

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$done = @(); $left = @()

function Stop-WithError($message) {
    Write-Host "❌ $message" -ForegroundColor Red
    exit 1
}
function Read-Hidden($prompt) {
    $secure = Read-Host $prompt -AsSecureString
    return (New-Object System.Net.NetworkCredential('', $secure)).Password
}
# نهێنییەکە لە ڕێگەی فایلێکی کاتییەوە دەدرێت بە gh، نەک لە هێڵی فەرماندا
function Set-GitHub($kind, $name, [byte[]]$bytes) {
    $tmp = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllBytes($tmp, $bytes)
        $p = Start-Process -FilePath $gh -ArgumentList @($kind, 'set', $name, '--repo', $repo) `
            -RedirectStandardInput $tmp -NoNewWindow -Wait -PassThru
        if ($p.ExitCode -ne 0) { Stop-WithError "$name دانەنرا." }
    } finally {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
}
# کلیلی service_role یان sb_secret: نابێت هەرگیز بچێتە ناو ئەپەکە
function Test-SecretKey($key) {
    if ($key -like 'sb_secret_*') { return $true }
    $parts = "$key" -split '\.'
    if ($parts.Count -ne 3) { return $false }
    $body = $parts[1].Replace('-', '+').Replace('_', '/')
    $body += '=' * ((4 - $body.Length % 4) % 4)
    try { return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($body)) -match 'service_role' } catch { return $false }
}
function Set-Text($kind, $name, $text) { Set-GitHub $kind $name ([Text.Encoding]::UTF8.GetBytes($text)) }

# ── GitHub CLI ──
$gh = (Get-Command gh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $gh) {
    Write-Host "پێویستە GitHub CLI دابمەزرێت (یەکجار). ئەم فەرمانە بنووسە، پاشان PowerShell دابخە و بیکەرەوە:" -ForegroundColor Yellow
    Write-Host "   winget install --id GitHub.cli" -ForegroundColor Cyan
    exit 1
}
& $gh auth status *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "🔑 چوونەژوورەوەی GitHub: وێبگەڕ دەکرێتەوە ..." -ForegroundColor Cyan
    & $gh auth login --web --git-protocol https --hostname github.com
    if ($LASTEXITCODE -ne 0) { Stop-WithError "نەچوویتە ژوورەوە." }
}
$remote = (git remote get-url origin) -replace '\.git$', ''
if ($remote -notmatch 'github\.com[:/](?<r>[^/]+/[^/]+)$') { Stop-WithError "ئەم فۆڵدەرە بە GitHub ـەوە نەبەستراوە." }
$repo = $Matches.r
Write-Host "📦 $repo" -ForegroundColor Cyan

# ── ١. Supabase ──
if (-not (Test-Path "supabase_config.json")) { Stop-WithError "فایلی supabase_config.json نییە." }
$cfg = Get-Content "supabase_config.json" -Raw -Encoding UTF8 | ConvertFrom-Json
if (Test-SecretKey $cfg.SUPABASE_ANON_KEY) { Stop-WithError "کلیلی نهێنی (service_role) لە supabase_config.json ـدایە! کلیلی anon / publishable دابنێ." }
Set-Text secret SUPABASE_URL $cfg.SUPABASE_URL
Set-Text secret SUPABASE_ANON_KEY $cfg.SUPABASE_ANON_KEY
$done += "Supabase (بیلدی Windows)"

# ── ٢. کلیلی واژۆی APK ──
$props = Join-Path (Join-Path $PSScriptRoot "android") "key.properties"
$jks = $null
if (Test-Path $props) {
    $line = Get-Content $props | Where-Object { $_ -match '^\s*storeFile\s*=' } | Select-Object -First 1
    if ($line) {
        $file = ($line -split '=', 2)[1].Trim()
        $jks = if ([IO.Path]::IsPathRooted($file)) { $file } else { Join-Path (Join-Path $PSScriptRoot "android") $file }
    }
}
if ($jks -and (Test-Path $jks -PathType Leaf)) {
    Set-Text secret ANDROID_KEYSTORE_B64 ([Convert]::ToBase64String([IO.File]::ReadAllBytes($jks)))
    Set-GitHub secret ANDROID_KEY_PROPS ([IO.File]::ReadAllBytes($props))
    $done += "کلیلی واژۆ (بیلدی APK)"
} else {
    $left += "APK: سەرەتا .\make_signing_key.ps1، پاشان ئەم فایلە دووبارە بکارێنە"
}

# ── ٣. ئاگادارکردنەوە ──
$google = Join-Path (Join-Path (Join-Path $PSScriptRoot "android") "app") "google-services.json"
if (Test-Path $google) {
    Set-GitHub secret GOOGLE_SERVICES_JSON ([IO.File]::ReadAllBytes($google))
    $done += "google-services.json (ئاگادارکردنەوە)"
} else {
    $left += "ئاگادارکردنەوە: android\app\google-services.json نییە"
}

# ── ٤. یەدەگی شەوانە ──
Write-Host ""
Write-Host "💾 یەدەگی شەوانە" -ForegroundColor Cyan
Write-Host "   لە supabase.com پڕۆژەکەت بکەرەوە ← دوگمەی Connect (سەرەوە) ← Session pooler ← دەقەکە کۆپی بکە."
Write-Host "   (postgresql://postgres.xxxx:[YOUR-PASSWORD]@aws-...pooler.supabase.com:5432/postgres)"
$url = (Read-Host "   دەقەکە لێرە دابنێ (یان Enter بۆ پەڕاندن)").Trim().Trim('"')
if ($url) {
    if ($url -notmatch '^postgres(ql)?://(?<user>[^:/@]+)(:(?<pass>.*))?@(?<host>[^/@]+)/(?<db>[^/?]+)') { Stop-WithError "ئەمە دەقی Connection نییە." }
    $user = $Matches.user; $srv = $Matches.host; $db = $Matches.db; $pass = $Matches.pass
    # پڕۆکسیی 6543 یەدەگی پێ ناگیرێت، و هێڵی ڕاستەوخۆ (db.xxx) لە GitHub ـەوە ناگاتێ
    if ($srv -notmatch 'pooler\.supabase\.com:5432$') { Stop-WithError "دەبێت «Session pooler» بێت: ...pooler.supabase.com:5432" }
    if (-not $pass -or $pass -match '^\[.*\]$') {
        Write-Host "   پاسۆردی داتابەیس: ئەگەر نایزانیت، Supabase ← Database ← Settings ← Reset database password."
        Write-Host "   (ئەپەکە ئەم پاسۆردە بەکارناهێنێت، بۆیە گۆڕینی هیچ شتێک تێک نادات.)"
        $pass = [uri]::EscapeDataString((Read-Hidden "   پاسۆردی داتابەیس"))
    }
    if (-not $pass) { Stop-WithError "پاسۆرد نەنووسرا." }
    Set-Text secret SUPABASE_DB_URL "postgresql://${user}:${pass}@${srv}/${db}"

    # وشەی نهێنی: یەک جار دروست دەکرێت و هەرگیز ناگۆڕدرێت، چونکە یەدەگە کۆنەکان بەوە دەکرێنەوە
    $safe = Join-Path $HOME "kalar-signing-backup"
    $passFile = Join-Path $safe "backup-passphrase.txt"
    if (Test-Path $passFile) {
        $phrase = ([IO.File]::ReadAllText($passFile)).Trim()
    } else {
        $abc = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
        $raw = New-Object byte[] 40
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        $rng.GetBytes($raw); $rng.Dispose()
        $phrase = -join ($raw | ForEach-Object { $abc[$_ % $abc.Length] })
        New-Item -ItemType Directory -Force -Path $safe | Out-Null
        [IO.File]::WriteAllText($passFile, $phrase, [Text.Encoding]::ASCII)
    }
    Set-Text secret BACKUP_PASSPHRASE $phrase
    $done += "یەدەگی شەوانە"
    Write-Host "   📁 وشەی کردنەوەی یەدەگ: $passFile" -ForegroundColor Yellow
    Write-Host "   ⚠️ ئەم فۆڵدەرە بۆ فلاش یان Drive ـی خۆت کۆپی بکە: بێ ئەو وشەیە یەدەگەکان ناکرێنەوە."
} else {
    $left += "یەدەگی شەوانە: دەقی Session pooler نەدرا"
}

# ── ٥. وێب (Firebase) ──
$project = $null
if (Test-Path ".firebaserc") { $project = (Get-Content ".firebaserc" -Raw -Encoding UTF8 | ConvertFrom-Json).projects.default }
if ($project) {
    Write-Host ""
    Write-Host "🌐 وێب ($project)" -ForegroundColor Cyan
    Write-Host "   https://console.firebase.google.com/project/$project/settings/serviceaccounts/adminsdk"
    Write-Host "   «Generate new private key» دابگرە: فایلێکی JSON دادەبەزێت."
    $path = (Read-Host "   فایلەکە ڕابکێشە ناو ئەم پەنجەرەیە و Enter (یان تەنها Enter بۆ پەڕاندن)").Trim().Trim('"', "'", '&', ' ')
    if ($path) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { Stop-WithError "ئەم فایلە نییە: $path" }
        $account = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($account.type -ne 'service_account' -or $account.project_id -ne $project) { Stop-WithError "ئەم فایلە کلیلی پڕۆژەی $project نییە." }
        Set-GitHub secret FIREBASE_SERVICE_ACCOUNT ([IO.File]::ReadAllBytes($path))
        Set-Text variable FIREBASE_PROJECT_ID $project
        $done += "وێب"
        Write-Host "   🧹 ئێستا ئەو فایلە لە Downloads بسڕەوە: $path" -ForegroundColor Yellow
    } else {
        $left += "وێب: کلیلی Firebase نەدرا (.\deploy_web.ps1 وەک پێشوو کار دەکات)"
    }
} else {
    $left += "وێب: ئەم کۆمپیوتەرە بە Firebase ـەوە نەبەستراوە (firebase use --add)"
}

Write-Host ""
foreach ($d in $done) { Write-Host "✅ $d" -ForegroundColor Green }
foreach ($l in $left) { Write-Host "⏭ $l" -ForegroundColor Yellow }
Write-Host ""
$ans = Read-Host "ئێستا یەکەم یەدەگ و بیلد دەست پێ بکات؟ (y/n)"
if ($ans -eq "y") {
    if ($done -contains "یەدەگی شەوانە") { & $gh workflow run backup.yml --repo $repo --ref main }
    & $gh workflow run release.yml --repo $repo --ref main
    if ($LASTEXITCODE -ne 0) { Write-Host "⚠️ دەستی پێ نەکرد: دڵنیابە گۆڕانکارییەکان لەسەر main ـن." -ForegroundColor Yellow }
}
Write-Host "📥 بیلد و یەدەگەکان: https://github.com/$repo/actions" -ForegroundColor Cyan
