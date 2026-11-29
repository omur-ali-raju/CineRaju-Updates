<#
.SYNOPSIS
    Updates app-version.json metadata (Mandatory flag, Min Supported Code, Release Notes, or APK URL)
    and pushes it to GitHub without re-uploading an APK.
.DESCRIPTION
    Supports -DryRun for safe preview without modifying remote GitHub files.
#>
[CmdletBinding()]
param(
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$deployRoot = $PSScriptRoot
$manifestPath = Join-Path $deployRoot "app-version.json"
$cfgPath = Join-Path $deployRoot "repo-config.json"
$logDir = Join-Path $deployRoot "logs"
New-Item -ItemType Directory -Path $logDir -Force | Out-Null

if (-not (Test-Path $manifestPath)) {
    Write-Host "[ERROR] app-version.json not found in $deployRoot" -ForegroundColor Red
    exit 1
}

$cur = Get-Content $manifestPath -Raw | ConvertFrom-Json

Write-Host ""
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "    CineRaju - Update Manifest Only          " -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host ("Current: v{0} (Code {1}, Min {2}, Mandatory={3})" -f $cur.latest_version_name, $cur.latest_version_code, $cur.min_supported_version_code, $cur.mandatory) -ForegroundColor Gray
Write-Host ""

if ($DryRun) {
    Write-Host "[DRY-RUN] Manifest is valid JSON. Ready for interactive edits." -ForegroundColor Yellow
    exit 0
}

$minIn = Read-Host "Minimum Supported Version Code [$($cur.min_supported_version_code)]"
$newMin = if ([string]::IsNullOrWhiteSpace($minIn)) { [int]$cur.min_supported_version_code } elseif ($minIn -match '^\d+$') { [int]$minIn } else { [int]$cur.min_supported_version_code }

$mandDefault = if ($cur.mandatory) { "Y/n" } else { "y/N" }
$mandIn = Read-Host "Mandatory Update? ($mandDefault)"
$newMandatory = if ([string]::IsNullOrWhiteSpace($mandIn)) { [bool]$cur.mandatory } else { $mandIn.Trim().ToLower() -in @("y", "yes", "true", "1") }

$urlIn = Read-Host "APK Download URL (Press Enter to keep current)"
$newUrl = if ([string]::IsNullOrWhiteSpace($urlIn)) { [string]$cur.apk_url } else { $urlIn.Trim() }
if ($newUrl -ne "" -and -not $newUrl.StartsWith("https://")) {
    Write-Host "[ERROR] APK Download URL must start with https://" -ForegroundColor Red
    exit 1
}

$editNotes = Read-Host "Update Release Notes? (y/N)"
$newNotes = @($cur.release_notes)
if ($editNotes.Trim().ToLower() -in @("y", "yes")) {
    Write-Host "Enter new Release Notes (one per line; empty line to finish):" -ForegroundColor Cyan
    $collected = @()
    while ($true) {
        $line = Read-Host "  -"
        if ([string]::IsNullOrWhiteSpace($line)) { break }
        $collected += $line.Trim()
    }
    if ($collected.Count -gt 0) { $newNotes = $collected }
}

# Backup previous manifest
$backupPath = Join-Path $logDir ("app-version-backup-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".json")
Copy-Item $manifestPath $backupPath -Force

$updated = [ordered]@{
    latest_version_code        = [int]$cur.latest_version_code
    latest_version_name        = [string]$cur.latest_version_name
    min_supported_version_code = $newMin
    mandatory                  = $newMandatory
    apk_url                    = $newUrl
    sha256                     = [string]$cur.sha256
    release_notes              = $newNotes
}
$prettyJson = ($updated | ConvertTo-Json -Depth 4) + "`n"
[System.IO.File]::WriteAllText($manifestPath, $prettyJson, (New-Object System.Text.UTF8Encoding($false)))

Write-Host "[OK] Updated local app-version.json (backup saved to $backupPath)." -ForegroundColor Green

if (Test-Path $cfgPath) {
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
    $branch = if ($cfg.branch) { $cfg.branch } else { "main" }
    $pushNow = Read-Host "Push updated app-version.json to GitHub ($($cfg.owner)/$($cfg.repo))? (Y/n)"
    if ([string]::IsNullOrWhiteSpace($pushNow) -or $pushNow.Trim().ToLower() -in @("y", "yes")) {
        Push-Location $deployRoot
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        try {
            & git fetch origin $branch 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                & git reset --mixed "origin/$branch" 2>&1 | Out-Null
            }
            [System.IO.File]::WriteAllText($manifestPath, $prettyJson, (New-Object System.Text.UTF8Encoding($false)))
            & git add -f app-version.json 2>&1 | Out-Null
            & git commit -m "Update app-version.json metadata (v$($updated.latest_version_name))" 2>&1 | Out-Null
            & git push origin $branch 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Write-Host "[OK] Pushed app-version.json to GitHub!" -ForegroundColor Green
                Write-Host "Public JSON URL: $($cfg.raw_json_url)" -ForegroundColor Cyan
            }
        } finally {
            $ErrorActionPreference = $prevEap
            Pop-Location
        }
    }
}
