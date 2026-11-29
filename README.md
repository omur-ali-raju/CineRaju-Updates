# CineRaju GitHub Deployment Package

Automates publishing **CineRaju Android APK** updates to your public GitHub repository **`CineRaju-Updates`** using GitHub Releases (for APK binaries) and `app-version.json` on `main` (for fast HTTPS version checks).

## Quick Commands (Windows PowerShell)

```powershell
# 1. Check prerequisites (Git, GitHub CLI, Auth)
.\requirements-check.ps1

# 2. First-time setup (connect to your existing CineRaju-Updates repo)
.\setup-github.ps1

# 3. Publish a new CineRaju.apk release (uploads APK + updates app-version.json)
.\publish-update.ps1

# 4. Safe preview without uploading anything
.\publish-update.ps1 -DryRun

# 5. Update manifest flags/notes only (without re-uploading APK)
.\update-manifest.ps1
```

## Public URLs After Publishing
- **Public Manifest JSON:** `https://raw.githubusercontent.com/<GITHUB_USERNAME>/CineRaju-Updates/main/app-version.json`
- **APK Download:** `https://github.com/<GITHUB_USERNAME>/CineRaju-Updates/releases/download/<TAG>/CineRaju-v<VERSION>-b<CODE>.apk`

For full step-by-step instructions in Bangla, open [`SETUP-GUIDE-BANGLA.md`](SETUP-GUIDE-BANGLA.md).
