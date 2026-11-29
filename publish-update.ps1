<#
.SYNOPSIS
    Publishes a new CineRaju Android APK release to GitHub Releases and updates app-version.json automatically.
.DESCRIPTION
    1. Lets you pick your signed CineRaju.apk (defaults to ..\CineRaju-Android\output\CineRaju.apk)
    2. Prompts for Version Name, Version Code, Min Supported Version Code, Mandatory flag, and Release Notes
    3. Validates APK file integrity (ZIP header) and prevents duplicate/lower Version Code
    4. Computes SHA-256 automatically
    5. Backs up previous app-version.json in logs/
    6. Creates GitHub Release & uploads APK as a Release Asset (NEVER commits APK into Git)
    7. Updates app-version.json with the real GitHub Release HTTPS download URL & pushes to main
    8. Verifies both public JSON URL and APK Release Asset URL
    Supports -DryRun for safe preview without uploading or pushing.
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [string]$ApkPath = "",
    [string]$VersionName = "",
    [int]$VersionCode = 0,
    [int]$MinSupportedCode = 0,
    [string]$MandatoryInput = "",
    [string[]]$Notes = @()
)

$ErrorActionPreference = "Stop"
$deployRoot = $PSScriptRoot
$manifestPath = Join-Path $deployRoot "app-version.json"
$cfgPath = Join-Path $deployRoot "repo-config.json"
$logDir = Join-Path $deployRoot "logs"
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$logFile = Join-Path $logDir ("publish-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".log")

function Write-Log([string]$Message, [string]$Color = "White") {
    $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Add-Content -Path $logFile -Value "[$stamp] $Message"
    Write-Host $Message -ForegroundColor $Color
}

function Test-ValidApkFile([string]$Path) {
    if (-not (Test-Path $Path -PathType Leaf)) { return "APK file not found: $Path" }
    if ([System.IO.Path]::GetExtension($Path).ToLower() -ne ".apk") { return "Selected file must have a .apk extension." }
    $len = (Get-Item $Path).Length
    if ($len -lt 1024) { return "File is too small ($len bytes) to be a valid APK." }
    $fs = [System.IO.File]::OpenRead($Path)
    try {
        $magic = New-Object byte[] 4
        $null = $fs.Read($magic, 0, 4)
        if ($magic[0] -ne 0x50 -or $magic[1] -ne 0x4B -or $magic[2] -ne 0x03 -or $magic[3] -ne 0x04) {
            return "File does not have a valid ZIP/APK binary header."
        }
    } finally {
        $fs.Dispose()
    }
    return ""
}

Write-Host ""
Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "    CineRaju Android - Publish APK Update    " -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan
if ($DryRun) {
    Write-Host "[MODE] DRY-RUN enabled (no GitHub changes will be made)" -ForegroundColor Yellow
}
Write-Host ""

# 1. Load repository configuration
if (-not (Test-Path $cfgPath)) {
    if ($DryRun) {
        $cfg = [PSCustomObject]@{
            owner = "GITHUB_USERNAME"
            repo = "CineRaju-Updates"
            branch = "main"
            raw_json_url = "https://raw.githubusercontent.com/GITHUB_USERNAME/CineRaju-Updates/main/app-version.json"
        }
        Write-Log "[DRY-RUN] repo-config.json not found; using placeholder owner for preview." "Yellow"
    } else {
        Write-Log "[ERROR] Repository not configured yet. Please run .\setup-github.ps1 first." "Red"
        exit 1
    }
} else {
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
}

$fullRepo = "$($cfg.owner)/$($cfg.repo)"
$branch = if ($cfg.branch) { $cfg.branch } else { "main" }

if (-not $DryRun) {
    if (-not (Get-Command git -ErrorAction SilentlyContinue) -or -not (Get-Command gh -ErrorAction SilentlyContinue)) {
        Write-Log "[ERROR] Git and GitHub CLI (gh) are required. Run .\requirements-check.ps1." "Red"
        exit 1
    }
    & gh auth status 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Log "[ERROR] GitHub CLI is not authenticated. Run .\setup-github.ps1 first." "Red"
        exit 1
    }
}

# 2. Read current app-version.json
$currentVersionCode = 0
if (Test-Path $manifestPath) {
    $curManifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
    if ($null -ne $curManifest.latest_version_code) {
        $currentVersionCode = [int]$curManifest.latest_version_code
    }
    Write-Log ("[INFO] Current manifest version: v{0} (code {1})" -f $curManifest.latest_version_name, $currentVersionCode) "Gray"
}

# 3. Select APK file
$defaultApk = Join-Path (Split-Path $deployRoot -Parent) "CineRaju-Android\output\CineRaju.apk"
if ([string]::IsNullOrWhiteSpace($ApkPath)) {
    if (Test-Path $defaultApk) {
        $entered = Read-Host "Path to CineRaju.apk [Press Enter for: $defaultApk]"
        $ApkPath = if ([string]::IsNullOrWhiteSpace($entered)) { $defaultApk } else { $entered.Trim('"').Trim() }
    } else {
        $ApkPath = (Read-Host "Enter full path to CineRaju.apk").Trim('"').Trim()
    }
}

$apkErr = Test-ValidApkFile $ApkPath
if ($apkErr -ne "") {
    Write-Log "[ERROR] $apkErr" "Red"
    exit 1
}
$apkFile = Get-Item $ApkPath
Write-Log ("[OK] Valid APK selected: {0} ({1:N2} MB)" -f $apkFile.Name, ($apkFile.Length / 1MB)) "Green"

# 4. Version Name
if ([string]::IsNullOrWhiteSpace($VersionName)) {
    $VersionName = (Read-Host "Enter Version Name (e.g. 1.0.1)").Trim()
}
if ($VersionName -notmatch '^[0-9]+(\.[0-9]+){1,3}([a-zA-Z0-9._-]*)?$') {
    Write-Log "[ERROR] Invalid Version Name format. Use semantic versioning like 1.0.1" "Red"
    exit 1
}

# 5. Version Code (strictly higher than current published code to prevent accidental downgrade/duplicate)
$suggestedCode = $currentVersionCode + 1
if ($VersionCode -le 0) {
    $codeStr = Read-Host "Enter Version Code (must be > $currentVersionCode) [$suggestedCode]"
    if ([string]::IsNullOrWhiteSpace($codeStr)) {
        $VersionCode = $suggestedCode
    } elseif ($codeStr -match '^\d+$') {
        $VersionCode = [int]$codeStr
    } else {
        Write-Log "[ERROR] Version Code must be a positive integer." "Red"
        exit 1
    }
}

if ($VersionCode -le $currentVersionCode -and -not [string]::IsNullOrWhiteSpace($curManifest.apk_url)) {
    Write-Log "[ERROR] Version Code ($VersionCode) must be greater than existing published Version Code ($currentVersionCode)." "Red"
    exit 1
}

# 6. Minimum Supported Version Code
if ($MinSupportedCode -le 0) {
    $minStr = Read-Host "Enter Minimum Supported Version Code [1]"
    $MinSupportedCode = if ([string]::IsNullOrWhiteSpace($minStr)) { 1 } elseif ($minStr -match '^\d+$') { [int]$minStr } else { 1 }
}
if ($MinSupportedCode -gt $VersionCode) { $MinSupportedCode = $VersionCode }

# 7. Mandatory Update flag
if ([string]::IsNullOrWhiteSpace($MandatoryInput)) {
    $MandatoryInput = Read-Host "Enable Mandatory Update? (y/N)"
}
$isMandatory = ($MandatoryInput.Trim().ToLower() -in @("y", "yes", "true", "1"))

# 8. Release Notes
if ($Notes.Count -eq 0) {
    Write-Host "Enter Release Notes (one item per line; press Enter on an empty line to finish):" -ForegroundColor Cyan
    $collected = @()
    while ($true) {
        $line = Read-Host "  -"
        if ([string]::IsNullOrWhiteSpace($line)) { break }
        $collected += $line.Trim()
    }
    if ($collected.Count -eq 0) { $collected = @("Performance improvements and bug fixes") }
    $Notes = $collected
}

# 9. Calculate SHA-256 automatically
Write-Log "[INFO] Calculating SHA-256 checksum..." "Cyan"
$sha256 = (Get-FileHash -Path $apkFile.FullName -Algorithm SHA256).Hash.ToLower()
Write-Log "[OK] SHA-256: $sha256" "Green"

$safeVer = ($VersionName -replace '[^a-zA-Z0-9._-]', '')
$tag = "v$safeVer-b$VersionCode"
$assetName = "CineRaju-v$safeVer-b$VersionCode.apk"
$expectedApkUrl = "https://github.com/$fullRepo/releases/download/$tag/$assetName"
$rawJsonUrl = "https://raw.githubusercontent.com/$fullRepo/$branch/app-version.json"

$newManifest = [ordered]@{
    latest_version_code        = $VersionCode
    latest_version_name        = $VersionName
    min_supported_version_code = $MinSupportedCode
    mandatory                  = $isMandatory
    apk_url                    = $expectedApkUrl
    sha256                     = $sha256
    release_notes              = $Notes
}

$prettyJson = ($newManifest | ConvertTo-Json -Depth 4) + "`n"

if ($DryRun) {
    Write-Host ""
    Write-Host "=== DRY-RUN PREVIEW ===" -ForegroundColor Yellow
    Write-Host "GitHub Repo:  $fullRepo (branch: $branch)"
    Write-Host "Release Tag:  $tag"
    Write-Host "Asset Name:   $assetName"
    Write-Host "APK URL:      $expectedApkUrl"
    Write-Host "Manifest URL: $rawJsonUrl"
    Write-Host ""
    Write-Host $prettyJson -ForegroundColor Gray
    Write-Log "[DRY-RUN] Preview completed with zero remote changes." "Green"
    exit 0
}

# 10. Backup previous app-version.json before modifying anything
$backupPath = Join-Path $logDir ("app-version-backup-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".json")
if (Test-Path $manifestPath) {
    Copy-Item $manifestPath $backupPath -Force
    Write-Log "[OK] Previous manifest backed up to $backupPath" "Gray"
}

# 11. Create GitHub Release & upload APK as a Release Asset FIRST (never publish manifest if APK upload fails!)
$tempAssetPath = Join-Path $env:TEMP $assetName
Copy-Item $apkFile.FullName $tempAssetPath -Force

$notesBody = "## CineRaju Android v$VersionName (Build $VersionCode)`n`n### What's New`n" +
    (($Notes | ForEach-Object { "- $_" }) -join "`n") +
    "`n`n**SHA-256:** ``$sha256``"

$releaseCreated = $false
try {
    Write-Log "[INFO] Creating GitHub Release '$tag' and uploading APK asset..." "Cyan"
    $prevGhEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $ghOut = & gh release create $tag $tempAssetPath `
        --repo $fullRepo `
        --target $branch `
        --title "CineRaju v$VersionName (Build $VersionCode)" `
        --notes $notesBody 2>&1
    $ghExit = $LASTEXITCODE
    $ErrorActionPreference = $prevGhEap
    if ($ghExit -ne 0) {
        throw "GitHub Release creation or APK asset upload failed: $ghOut"
    }
    $releaseCreated = $true

    # Query actual asset download URL from GitHub API
    $prevGhEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $actualUrl = (& gh release view $tag --repo $fullRepo --json assets --jq ".assets[0].url" 2>$null)
    $ErrorActionPreference = $prevGhEap
    if (-not [string]::IsNullOrWhiteSpace($actualUrl) -and $actualUrl.StartsWith("https://")) {
        $newManifest.apk_url = $actualUrl.Trim()
        $prettyJson = ($newManifest | ConvertTo-Json -Depth 4) + "`n"
    }
    Write-Log "[OK] APK uploaded to GitHub Releases: $($newManifest.apk_url)" "Green"

    # 12. Write updated app-version.json (UTF-8 without BOM) & push ONLY app-version.json to main
    [System.IO.File]::WriteAllText($manifestPath, $prettyJson, (New-Object System.Text.UTF8Encoding($false)))

    Push-Location $deployRoot
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        & git fetch origin $branch 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            & git reset --mixed "origin/$branch" 2>&1 | Out-Null
        }
        # Re-write manifest after reset to guarantee latest content
        [System.IO.File]::WriteAllText($manifestPath, $prettyJson, (New-Object System.Text.UTF8Encoding($false)))
        & git add -f app-version.json 2>&1 | Out-Null
        & git commit -m "Release CineRaju v$VersionName (code $VersionCode)" 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "Git commit of app-version.json failed."
        }
        & git push -u origin $branch 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "Git push to origin/$branch failed."
        }
        Write-Log "[OK] Committed and pushed app-version.json to $fullRepo ($branch)." "Green"
    } finally {
        $ErrorActionPreference = $prevEap
        Pop-Location
    }
} catch {
    Write-Log "[ERROR] Publishing failed: $($_.Exception.Message)" "Red"
    if (Test-Path $backupPath) {
        Copy-Item $backupPath $manifestPath -Force
        Write-Log "[INFO] Restored previous app-version.json backup." "Yellow"
    }
    if ($releaseCreated) {
        Write-Log "[WARN] Rolling back GitHub Release '$tag' because manifest push failed..." "Yellow"
        & gh release delete $tag --repo $fullRepo --yes --cleanup-tag 2>$null | Out-Null
    }
    exit 1
} finally {
    if (Test-Path $tempAssetPath) { Remove-Item $tempAssetPath -Force -ErrorAction SilentlyContinue }
}

# 13. Verify public JSON URL and APK Release Asset URL
Write-Log "[INFO] Verifying public GitHub URLs..." "Cyan"
Start-Sleep -Seconds 2

$jsonVerified = $false
try {
    $rawCheck = & curl.exe -sSL --max-time 15 "$rawJsonUrl?t=$(Get-Date -Format 'yyyyMMddHHmmss')"
    $parsedRemote = $rawCheck | ConvertFrom-Json
    if ([int]$parsedRemote.latest_version_code -eq $VersionCode) {
        $jsonVerified = $true
        Write-Log "[OK] Verified public JSON URL returns v$($parsedRemote.latest_version_name) (code $VersionCode)." "Green"
    } else {
        Write-Log "[WARN] GitHub Raw CDN may take up to 60 seconds to refresh cache (currently showing code $($parsedRemote.latest_version_code))." "Yellow"
    }
} catch {
    Write-Log "[WARN] Could not verify Raw JSON immediately: $($_.Exception.Message)" "Yellow"
}

$apkVerified = $false
try {
    $headStatus = & curl.exe -sSIL --max-time 15 -o NUL -w "%{http_code}" $newManifest.apk_url
    if ($headStatus -eq "200") {
        $apkVerified = $true
        Write-Log "[OK] Verified APK Release Asset URL is publicly downloadable (HTTP 200)." "Green"
    } else {
        Write-Log "[WARN] APK Release Asset returned HTTP $headStatus." "Yellow"
    }
} catch {
    Write-Log "[WARN] Could not verify APK URL immediately: $($_.Exception.Message)" "Yellow"
}

Write-Host ""
Write-Host "=============================================" -ForegroundColor Green
Write-Host "   CineRaju Update Published Successfully!   " -ForegroundColor Green
Write-Host "=============================================" -ForegroundColor Green
Write-Host "Version:         v$VersionName (Code $VersionCode)" -ForegroundColor White
Write-Host "Mandatory:       $isMandatory" -ForegroundColor White
Write-Host "SHA-256:         $sha256" -ForegroundColor Yellow
Write-Host "Public JSON URL: $rawJsonUrl" -ForegroundColor Cyan
Write-Host "APK Download:    $($newManifest.apk_url)" -ForegroundColor Cyan
Write-Host "Log File:        $logFile" -ForegroundColor Gray
Write-Host ""
