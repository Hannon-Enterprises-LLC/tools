<#
.\Create-PromptLibrary.ps1 `
    -RelativePath "." `
    -InitializeGit
C:\Working\github\tools\src\scripts\Admin\AdminCreatePromptFolders.ps1 -RelativePath "." -InitializeGit
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $false)]
    [string]$RelativePath = ".",

    [Parameter(Mandatory = $false)]
    [switch]$InitializeGit
)

$ErrorActionPreference = "Stop"

# Resolve the root path relative to the current directory
$rootPath = Join-Path -Path (Get-Location).Path `
                      -ChildPath $RelativePath

$rootPath = [System.IO.Path]::GetFullPath($rootPath)

$libraryPath = Join-Path $rootPath "prompt-library"

# Define the folder structure
$folders = @(
    "ad-hoc"
    "ad-hoc/inbox"
    "ad-hoc/experiments"
    "ad-hoc/archived"
    "architecture"
    "azure"
    "terraform"
    "dotnet"
    "integrations"
    "integrations/walmart"
    "integrations/amazon"
    "integrations/ebay"
    "testing"
    "security"
    "troubleshooting"
    "code-review"
)

Write-Host "`nCreating Prompt Library" -ForegroundColor Cyan
Write-Host "Location: $libraryPath`n"

# Create the root directory
New-Item -ItemType Directory `
    -Path $libraryPath -Force | Out-Null

# Create the folder structure
foreach ($folder in $folders) {

    $folderPath = Join-Path $libraryPath $folder

    if (-not (Test-Path -LiteralPath $folderPath)) {

        New-Item -ItemType Directory `
            -Path $folderPath -Force | Out-Null

        Write-Host "[CREATED] $folder" `
            -ForegroundColor Green
    }
    else {
        Write-Host "[EXISTS]  $folder" `
            -ForegroundColor Yellow
    }

    # Optionally create .gitkeep files
    if ($InitializeGit) {

        $gitKeepPath = Join-Path $folderPath ".gitkeep"

        if (-not (Test-Path -LiteralPath $gitKeepPath)) {
            New-Item -ItemType File `
                -Path $gitKeepPath | Out-Null
        }
    }
}

Write-Host "`nPrompt library created successfully." `
    -ForegroundColor Green

Write-Host "Root: $libraryPath"

# Display the resulting folder structure
tree $libraryPath