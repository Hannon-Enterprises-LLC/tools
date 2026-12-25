[CmdletBinding()]
param(
    [string]$Destination = 'C:\working\github'
)

$ErrorActionPreference = 'Stop'
$Owner = 'patrickhannon'
$Repositories = @(
    'com.haenllc.infra'
    'com.haenllc.lib'
    'com.haenllc.domain'
    'com.haenllc.func'
    'com.haenllc.api'
)

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw 'Git is not installed or is not on PATH.'
}

New-Item -ItemType Directory -Path $Destination -Force | Out-Null

$Cloned = @()
$Skipped = @()
$Failed = @()

foreach ($Repository in $Repositories) {
    $Url = "https://github.com/$Owner/$Repository.git"
    $LocalPath = Join-Path $Destination $Repository

    if (Test-Path -LiteralPath $LocalPath) {
        if (Test-Path -LiteralPath (Join-Path $LocalPath '.git')) {
            Write-Host "Already cloned: $Repository" -ForegroundColor Yellow
            $Skipped += $Repository
        }
        else {
            Write-Warning "Path already exists and is not a Git working copy: $LocalPath"
            $Failed += $Repository
        }
        continue
    }

    Write-Host "Cloning $Repository..." -ForegroundColor Cyan

    try {
        git clone -- $Url $LocalPath
        if ($LASTEXITCODE -ne 0) {
            throw "git clone exited with code $LASTEXITCODE."
        }

        $Cloned += $Repository
        Write-Host "Cloned: $Repository" -ForegroundColor Green
    }
    catch {
        Write-Warning "Failed to clone ${Repository}: $($_.Exception.Message)"
        $Failed += $Repository
    }
}

Write-Host "`nDestination: $Destination"
Write-Host "Cloned:  $($Cloned.Count)" -ForegroundColor Green
Write-Host "Skipped: $($Skipped.Count)" -ForegroundColor Yellow
Write-Host "Failed:  $($Failed.Count)"

if ($Failed.Count -gt 0) {
    Write-Warning "Failed repositories: $($Failed -join ', ')"
    exit 1
}
