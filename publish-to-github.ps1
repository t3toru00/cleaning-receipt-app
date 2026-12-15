param(
    [string]$RepoUrl
)

$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "  Cleaning Receipt iOS App - GitHub .IPA Builder Setup" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host ""

if (-not $RepoUrl) {
    Write-Host "1. Create a new EMPTY repository at: https://github.com/new" -ForegroundColor Yellow
    Write-Host "   (Do NOT check 'Add a README file')" -ForegroundColor Yellow
    Write-Host ""
    $RepoUrl = Read-Host "2. Paste your GitHub repository URL (e.g. https://github.com/yourname/cleaning-receipt.git)"
}

$RepoUrl = $RepoUrl.Trim()
if (-not $RepoUrl) {
    Write-Host "No repository URL entered. Exiting." -ForegroundColor Red
    exit 1
}

if (git remote | Select-String -Pattern "^origin$") {
    git remote set-url origin $RepoUrl
} else {
    git remote add origin $RepoUrl
}

git branch -M main
Write-Host ""
Write-Host "Pushing project to GitHub (this triggers the automatic iOS .ipa build)..." -ForegroundColor Green
git push -u origin main

$cleanWebUrl = $RepoUrl -replace '\.git$', ''
Write-Host ""
Write-Host "SUCCESS! GitHub is now building CleaningReceiptApp.ipa on a macOS runner." -ForegroundColor Green
Write-Host "Download your .ipa in ~2 minutes from:" -ForegroundColor Cyan
Write-Host "  -> Actions:  $cleanWebUrl/actions" -ForegroundColor White
Write-Host "  -> Releases: $cleanWebUrl/releases" -ForegroundColor White
Write-Host ""
Start-Process "$cleanWebUrl/actions"
