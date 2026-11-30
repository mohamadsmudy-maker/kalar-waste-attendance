# deploy_web.ps1 — دروستکردن و بڵاوکردنەوەی وێب لەسەر Firebase Hosting (وەک ڕێبەری کەلار)
# یەکەمجار:  npm install -g firebase-tools ; firebase login ; firebase use --add
# پاشان هەموو جارێک:  .\deploy_web.ps1

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

& "$PSScriptRoot\build_web.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "🚀 بڵاوکردنەوە لەسەر Firebase ..." -ForegroundColor Cyan
firebase deploy --only hosting
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "✅ تەواو — لینکەکە لە سەرەوە نووسراوە (Hosting URL)" -ForegroundColor Green
