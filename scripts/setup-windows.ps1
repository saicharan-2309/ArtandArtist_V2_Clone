<#
.SYNOPSIS
  Installs the toolchain and bootstraps the workspace on Windows.

.DESCRIPTION
  Run from the repo root in a normal (non-admin) PowerShell:
      powershell -ExecutionPolicy Bypass -File scripts\setup-windows.ps1
  Re-runnable: each step skips work that is already done.
  Note: iOS builds need macOS/Xcode; on Windows you develop and test against Android,
  and CI (macos runner) compiles iOS.
#>
param(
  [string]$FlutterDir = "C:\src\flutter",
  [switch]$SkipInstall
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

function Test-Cmd($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

function Install-Winget($id) {
  Write-Host "==> winget install $id"
  winget install --id $id --exact --silent --accept-package-agreements --accept-source-agreements
}

function Refresh-Path {
  $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" +
              [Environment]::GetEnvironmentVariable("Path", "User")
}

if (-not $SkipInstall) {
  if (-not (Test-Cmd winget)) { throw "winget not found. Install 'App Installer' from the Microsoft Store." }

  if (-not (Test-Cmd git)) { Install-Winget "Git.Git" }
  # The 'python' on PATH may be the Microsoft Store stub; check for a real interpreter.
  if (-not (Test-Cmd py)) { Install-Winget "Python.Python.3.12" }
  if (-not (Test-Cmd node)) { Install-Winget "OpenJS.NodeJS.LTS" }
  if (-not (Test-Cmd docker)) { Install-Winget "Docker.DockerDesktop" }
  if (-not (Test-Cmd gcloud)) { Install-Winget "Google.CloudSDK" }
  if (-not (Test-Path "$env:LOCALAPPDATA\Google\AndroidStudio*") -and
      -not (Test-Path "$env:ProgramFiles\Android\Android Studio")) {
    Install-Winget "Google.AndroidStudio"
  }
  Refresh-Path

  if (-not (Test-Cmd flutter)) {
    if (-not (Test-Path $FlutterDir)) {
      Write-Host "==> Cloning Flutter stable into $FlutterDir"
      New-Item -ItemType Directory -Force (Split-Path $FlutterDir) | Out-Null
      git clone https://github.com/flutter/flutter.git -b stable $FlutterDir
    }
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($userPath -notlike "*$FlutterDir\bin*") {
      [Environment]::SetEnvironmentVariable("Path", "$userPath;$FlutterDir\bin", "User")
    }
    Refresh-Path
  }
}

# --- Mobile -----------------------------------------------------------------
Push-Location "$root\mobile"
try {
  if (-not (Test-Path "android")) {
    # Generates android/ and ios/ around the existing lib/ without overwriting it.
    flutter create --org in.artonym --project-name artonym --platforms android,ios .
  }
  if (-not (Test-Path "env\dev.json")) { Copy-Item "env\dev.example.json" "env\dev.json" }
  flutter pub get
} finally { Pop-Location }

# --- Backend ----------------------------------------------------------------
Push-Location "$root\backend"
try {
  if (-not (Test-Path ".venv")) { py -3.12 -m venv .venv }
  & .\.venv\Scripts\python.exe -m pip install --upgrade pip
  & .\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
  if (-not (Test-Path ".env")) { Copy-Item ".env.example" ".env" }
} finally { Pop-Location }

# --- Git --------------------------------------------------------------------
if (-not (Test-Path "$root\.git")) { git -C $root init -b main }

Write-Host ""
Write-Host "Done. Next steps:"
Write-Host "  1. flutter doctor            (accept Android licenses: flutter doctor --android-licenses)"
Write-Host "  2. Fill in backend\.env and mobile\env\dev.json"
Write-Host "  3. npx supabase start; npx supabase db reset   (local Postgres + seed)"
Write-Host "  4. docker compose up          (API on :8000, worker, Redis)"
Write-Host "  5. cd mobile; flutter run --dart-define-from-file=env/dev.json"
