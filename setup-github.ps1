<#
.SYNOPSIS
    Connects this CineRaju-GitHub-Deployment folder to your existing GitHub repository (CineRaju-Updates).
.DESCRIPTION
    - Verifies Git and GitHub CLI (gh)
    - Authenticates securely via GitHub CLI OAuth (never asks you to paste a token into scripts)
    - Verifies your existing public CineRaju-Updates repository
    - Configures local Git remote on branch 'main' and writes repo-config.json
    - Compatible with Windows PowerShell 5.1 and PowerShell 7+
#>
[CmdletBinding()]
param(
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$deployRoot = $PSScriptRoot
$logDir = Join-Path $deployRoot "logs"
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$logFile = Join-Path $logDir ("setup-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".log")

function Write-Log([string]$Message, [string]$Color = "White") {
    $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $logFile -Value "[$stamp] $Message"
    Write-Host $Message -ForegroundColor $Color
}

Write-Host ""
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "     CineRaju GitHub Deployment - Setup      " -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host ""

# 1. Verify Git & GitHub CLI
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Log "[ERROR] Git is not installed." "Red"
    Write-Host "Install Git first:" -ForegroundColor Yellow
    Write-Host "  winget install --id Git.Git -e --source winget" -ForegroundColor White
    Write-Host "Or download from: https://git-scm.com/download/win" -ForegroundColor White
    exit 1
}

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Log "[ERROR] GitHub CLI (gh) is not installed." "Red"
    Write-Host "Install GitHub CLI first:" -ForegroundColor Yellow
    Write-Host "  winget install --id GitHub.cli -e --source winget" -ForegroundColor White
    Write-Host "Or download from: https://cli.github.com/" -ForegroundColor White
    exit 1
}

Write-Log "[OK] Git and GitHub CLI detected." "Green"

if ($DryRun) {
    Write-Log "[DRY-RUN] Setup validation passed. No authentication or git changes were performed." "Yellow"
    exit 0
}

# 2. Authenticate securely via GitHub CLI
& gh auth status 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Log "[INFO] Launching secure GitHub CLI login (browser OAuth)..." "Yellow"
    Write-Host "Follow the prompts: Choose GitHub.com -> HTTPS -> Login with a web browser." -ForegroundColor Cyan
    & gh auth login -h github.com -p https -w
    if ($LASTEXITCODE -ne 0) {
        Write-Log "[ERROR] GitHub CLI authentication failed." "Red"
        exit 1
    }
}

$detectedUser = (& gh api user --jq ".login" 2>$null)
if (-not $detectedUser) { $detectedUser = "" }
Write-Log "[OK] Authenticated with GitHub CLI as: $detectedUser" "Green"

# Configure Git to use gh as credential helper securely
& gh auth setup-git 2>$null

# 3. Ask for GitHub username & repository
$promptUser = if ($detectedUser -ne "") { "Enter your GitHub username [$detectedUser]" } else { "Enter your GitHub username" }
$owner = Read-Host $promptUser
if ([string]::IsNullOrWhiteSpace($owner)) { $owner = $detectedUser }
$owner = $owner.Trim()
if ($owner -notmatch '^[a-zA-Z0-9-]+$') {
    Write-Log "[ERROR] Invalid GitHub username format." "Red"
    exit 1
}

$repo = "CineRaju-Updates"
$branch = "main"
$fullRepo = "$owner/$repo"

# 4. Verify repository exists & check visibility
Write-Log "[INFO] Checking repository $fullRepo on GitHub..." "Cyan"
$repoJson = & gh repo view $fullRepo --json name,visibility,defaultBranchRef,url 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Log "[ERROR] Could not access repository '$fullRepo'." "Red"
    Write-Host "Make sure https://github.com/$fullRepo exists and your GitHub account has push access." -ForegroundColor Yellow
    exit 1
}

$repoInfo = $repoJson | ConvertFrom-Json
if ($repoInfo.visibility -ne "PUBLIC") {
    Write-Log "[WARN] Repository $fullRepo is currently $($repoInfo.visibility). It should be PUBLIC so Android devices can download updates!" "Yellow"
} else {
    Write-Log "[OK] Verified PUBLIC repository: $($repoInfo.url)" "Green"
}

if ($repoInfo.defaultBranchRef -and $repoInfo.defaultBranchRef.name) {
    $branch = $repoInfo.defaultBranchRef.name
}

# 5. Initialize local git workspace cleanly (ONLY inside CineRaju-GitHub-Deployment)
Push-Location $deployRoot
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
try {
    $remoteUrl = "https://github.com/$fullRepo.git"
    if (-not (Test-Path (Join-Path $deployRoot ".git"))) {
        & git init -b $branch 2>&1 | Out-Null
        & git remote add origin $remoteUrl 2>&1 | Out-Null
        Write-Log "[OK] Initialized local Git workspace with remote $remoteUrl" "Green"
    } else {
        $curRemote = (& git remote get-url origin 2>$null)
        if ($curRemote -ne $remoteUrl) {
            & git remote set-url origin $remoteUrl 2>&1 | Out-Null
        }
        Write-Log "[OK] Updated Git remote origin to $remoteUrl" "Green"
    }

    # Fetch remote branch safely (git writes normal progress to stderr in PS 5.1)
    & git fetch origin $branch 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
        & git checkout -B $branch 2>&1 | Out-Null
        & git reset --mixed "origin/$branch" 2>&1 | Out-Null
        Write-Log "[OK] Connected and synced with remote branch '$branch'." "Green"
    } else {
        & git checkout -B $branch 2>&1 | Out-Null
        Write-Log "[OK] Prepared local branch '$branch'." "Green"
    }
} finally {
    $ErrorActionPreference = $prevEap
    Pop-Location
}

# 6. Save non-secret workspace configuration (repo-config.json is gitignored)
$configObj = [ordered]@{
    owner        = $owner
    repo         = $repo
    branch       = $branch
    repo_url     = "https://github.com/$fullRepo"
    raw_json_url = "https://raw.githubusercontent.com/$owner/$repo/$branch/app-version.json"
    configured_at = (Get-Date -Format "o")
}
$cfgPath = Join-Path $deployRoot "repo-config.json"
$cfgJson = $configObj | ConvertTo-Json -Depth 3
[System.IO.File]::WriteAllText($cfgPath, $cfgJson, (New-Object System.Text.UTF8Encoding($false)))

Write-Host ""
Write-Host "=============================================" -ForegroundColor Green
Write-Host "   GitHub Deployment Setup Complete!         " -ForegroundColor Green
Write-Host "=============================================" -ForegroundColor Green
Write-Host "Repository:      https://github.com/$fullRepo" -ForegroundColor White
Write-Host "Public JSON URL: $($configObj.raw_json_url)" -ForegroundColor Cyan
Write-Host ""
Write-Host "Next step: Run .\publish-update.ps1 to publish your first CineRaju APK!" -ForegroundColor Yellow
