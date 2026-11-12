# One-time setup (Windows PowerShell): creates a permanent Android signing key
# and stores it as GitHub Actions secrets so every CI build uses the same key.
# Requirements: JDK (keytool on PATH) and GitHub CLI (gh auth login).
# Usage: .\scripts\setup-signing.ps1 [-Repo owner/repo]
param([string]$Repo = "")

$ErrorActionPreference = "Stop"
$keystore = "salat-tracker-release.jks"
$alias = "salattracker"
$repoArgs = @()
if ($Repo) { $repoArgs = @("--repo", $Repo) }

$secure = Read-Host "Keystore password (min 6 chars)" -AsSecureString
$pass = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))

if (-not (Test-Path $keystore)) {
  keytool -genkeypair -v -keystore $keystore -storetype JKS -alias $alias `
    -keyalg RSA -keysize 2048 -validity 10000 -storepass $pass -keypass $pass `
    -dname "CN=Salat Tracker, O=Salat Tracker, C=US"
}

$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path $keystore)))
$b64   | gh secret set ANDROID_KEYSTORE_BASE64 @repoArgs
$pass  | gh secret set ANDROID_KEYSTORE_PASSWORD @repoArgs
$alias | gh secret set ANDROID_KEY_ALIAS @repoArgs
$pass  | gh secret set ANDROID_KEY_PASSWORD @repoArgs

Write-Host "`nDone. Secrets saved to GitHub."
Write-Host "IMPORTANT: back up $keystore and its password somewhere safe and never commit it."
