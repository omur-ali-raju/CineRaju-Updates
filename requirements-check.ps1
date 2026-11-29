<#
.SYNOPSIS
    Checks all prerequisites for CineRaju GitHub Deployment (Git, GitHub CLI, Auth, Network).
.DESCRIPTION
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = "Continue"

Write-Host ""
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "   CineRaju GitHub Deployment - System Check " -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host ""

$allOk = $true

# 1. PowerShell version
Write-Host ("[INFO] PowerShell Version: {0}" -f $PSVersionTable.PSVersion.ToString()) -ForegroundColor Gray

# 2. Check Git
$gitCmd = Get-Command git -ErrorAction SilentlyContinue
if ($gitCmd) {
    $gitVer = (& git --version 2>$null)
    Write-Host "[OK]   Git installed: $gitVer" -ForegroundColor Green
} else {
    $allOk = $false
    Write-Host "[FAIL] Git is NOT installed." -ForegroundColor Red
    Write-Host "       Install via: winget install --id Git.Git -e --source winget" -ForegroundColor Yellow
}

# 3. Check GitHub CLI (gh)
$ghCmd = Get-Command gh -ErrorAction SilentlyContinue
if ($ghCmd) {
    $ghVer = (& gh --version 2>$null | Select-Object -First 1)
    Write-Host "[OK]   GitHub CLI installed: $ghVer" -ForegroundColor Green
} else {
    $allOk = $false
    Write-Host "[FAIL] GitHub CLI (gh) is NOT installed." -ForegroundColor Red
    Write-Host "       Install via: winget install --id GitHub.cli -e --source winget" -ForegroundColor Yellow
}

# 4. Check GitHub CLI authentication (if gh is installed)
if ($ghCmd) {
    & gh auth status 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
        $ghUser = (& gh api user --jq ".login" 2>$null)
        Write-Host "[OK]   GitHub CLI authenticated as: $ghUser" -ForegroundColor Green
    } else {
        Write-Host "[WARN] GitHub CLI is not logged in yet. Run .\setup-github.ps1 or 'gh auth login'." -ForegroundColor Yellow
    }
}

# 5. Check app-version.json validity
$manifestPath = Join-Path $PSScriptRoot "app-version.json"
if (Test-Path $manifestPath) {
    try {
        $parsed = Get-Content $manifestPath -Raw | ConvertFrom-Json
        if ($null -ne $parsed.latest_version_code) {
            Write-Host ("[OK]   app-version.json valid (Current v{0}, code {1})" -f $parsed.latest_version_name, $parsed.latest_version_code) -ForegroundColor Green
        } else {
            $allOk = $false
            Write-Host "[FAIL] app-version.json is missing required fields." -ForegroundColor Red
        }
    } catch {
        $allOk = $false
        Write-Host "[FAIL] app-version.json is not valid JSON: $($_.Exception.Message)" -ForegroundColor Red
    }
} else {
    $allOk = $false
    Write-Host "[FAIL] app-version.json not found in $PSScriptRoot" -ForegroundColor Red
}

# 6. Check built APK availability (optional info)
$defaultApk = Join-Path (Split-Path $PSScriptRoot -Parent) "CineRaju-Android\output\CineRaju.apk"
if (Test-Path $defaultApk) {
    $apkInfo = Get-Item $defaultApk
    Write-Host ("[OK]   Found built APK: {0} ({1:N2} MB)" -f $apkInfo.FullName, ($apkInfo.Length / 1MB)) -ForegroundColor Green
} else {
    Write-Host "[INFO] Default APK not found at ..\CineRaju-Android\output\CineRaju.apk (you can pick any APK when publishing)." -ForegroundColor Gray
}

# 7. Check repo-config.json
$cfgPath = Join-Path $PSScriptRoot "repo-config.json"
if (Test-Path $cfgPath) {
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
    Write-Host ("[OK]   Configured repository: {0}/{1} (branch: {2})" -f $cfg.owner, $cfg.repo, $cfg.branch) -ForegroundColor Green
} else {
    Write-Host "[INFO] Repository not linked yet. Run .\setup-github.ps1 to connect CineRaju-Updates." -ForegroundColor Yellow
}

Write-Host ""
if ($allOk) {
    Write-Host "All core requirements look good!" -ForegroundColor Green
    exit 0
} else {
    Write-Host "Please install the missing requirement(s) above, reopen PowerShell, and re-run .\requirements-check.ps1." -ForegroundColor Red
    exit 1
}
