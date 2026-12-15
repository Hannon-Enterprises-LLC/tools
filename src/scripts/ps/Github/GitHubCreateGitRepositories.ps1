<#
.\GitHubCreateGitRepositories.ps1 -RepositoryName us-hannonenterprises-llc-rag -Visibility public -Owner Hannon-Enterprises-LLC
.\GitHubCreateGitRepositories.ps1 `
    -RepositoryName CqrsMediatorDemo `
    -Visibility private `
    -Owner patrickhannon

C:\Working\github\tools\src\scripts\ps\Github\GitHubCreateGitRepositories.ps1 -RepositoryName CqrsMediatorDemo -Visibility private -Owner patrickhannon
#>
[CmdletBinding()]
param(
    [string]$SourcePath = 'C:\Working\github\test_code_for_tech_interviews\CqrsMediatorDemo',
    [string]$RepositoryName,
    [string]$Owner,
    [ValidateSet('private', 'public', 'internal')]
    [string]$Visibility = 'private',
    [string]$Description,
    [ValidateNotNullOrEmpty()]
    [string]$RemoteName = 'origin'
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw 'Git was not found. Install Git and ensure it is available on PATH.'
}
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'GitHub CLI (gh) was not found. Install it and ensure it is available on PATH.'
}

$resolvedSourcePath = (Resolve-Path -LiteralPath $SourcePath -ErrorAction Stop).Path
if (-not (Test-Path -LiteralPath $resolvedSourcePath -PathType Container)) {
    throw "Source path is not a directory: $resolvedSourcePath"
}

if ([string]::IsNullOrWhiteSpace($RepositoryName)) {
    $RepositoryName = Split-Path -Path $resolvedSourcePath -Leaf
}
$Visibility = $Visibility.ToLowerInvariant()

$repository = if ([string]::IsNullOrWhiteSpace($Owner)) {
    $RepositoryName
}
else {
    "$Owner/$RepositoryName"
}

& gh auth status
if ($LASTEXITCODE -ne 0) {
    throw 'GitHub CLI is not authenticated. Run "gh auth login" and try again.'
}

$gitDirectory = Join-Path -Path $resolvedSourcePath -ChildPath '.git'
if (-not (Test-Path -LiteralPath $gitDirectory)) {
    & git -C $resolvedSourcePath init -b main
    if ($LASTEXITCODE -ne 0) {
        throw 'Failed to initialize the source directory as a Git repository.'
    }
}

$gitIgnorePath = Join-Path -Path $resolvedSourcePath -ChildPath '.gitignore'
if (-not (Test-Path -LiteralPath $gitIgnorePath)) {
    @'
bin/
obj/
TestResults/
node_modules/
.env
.env.*
!.env.example
.vs/
'@ | Set-Content -LiteralPath $gitIgnorePath -Encoding Ascii
}

$remotes = & git -C $resolvedSourcePath remote
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to list Git remotes.'
}
if ($remotes -ccontains $RemoteName) {
    throw "Git remote '$RemoteName' already exists. Choose another value with -RemoteName."
}

& git -C $resolvedSourcePath add --all
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to stage source files.'
}

$pendingChanges = & git -C $resolvedSourcePath status --porcelain
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to inspect Git status.'
}
if ($pendingChanges) {
    & git -C $resolvedSourcePath commit -m 'Initial commit'
    if ($LASTEXITCODE -ne 0) {
        throw 'Failed to create the initial commit.'
    }
}
else {
    & git -C $resolvedSourcePath rev-parse --verify --quiet HEAD *> $null
    if ($LASTEXITCODE -ne 0) {
        throw 'The source directory has no files to commit.'
    }
}

$ghArguments = @(
    'repo', 'create', $repository,
    "--$Visibility",
    '--source', $resolvedSourcePath,
    '--remote', $RemoteName,
    '--push'
)
if (-not [string]::IsNullOrWhiteSpace($Description)) {
    $ghArguments += @('--description', $Description)
}

& gh @ghArguments
if ($LASTEXITCODE -ne 0) {
    throw "Failed to create or push GitHub repository '$repository'."
}
