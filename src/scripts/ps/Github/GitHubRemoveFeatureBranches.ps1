#Requires -Version 5.1
<#
.SYNOPSIS
Preview every remote branch except main on GitHub. Use -Delete to confirm each removal.
.EXAMPLE
.\GitHubRemoveFeatureBranches.ps1
.EXAMPLE

.EXAMPLE
.\GitHubRemoveFeatureBranches.ps1 -Delete
.NOTES
Requires Git and an authenticated GitHub CLI (gh auth login).
Unmerged branches and branches with open PRs are included. GitHub rules still apply.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param([switch] $Delete)

$ErrorActionPreference = 'Stop'
$repo = 'Hannon-Enterprises-LLC/us-hannonenterprisesllc-api'
$remote = "https://github.com/$repo.git"

function Get-RepositoryData {
    param([string] $Endpoint, [string] $Query)
    $result = & gh api --hostname github.com $Endpoint --paginate --jq $Query
    if ($LASTEXITCODE -ne 0) { throw "GitHub lookup failed for $Endpoint. Check gh auth status." }
    return $result
}

$branches = @(Get-RepositoryData "repos/$repo/branches?per_page=100" '.[] | [.name, .protected, .commit.sha] | @tsv')
$gitDir = $null
$failed = @()
try {
    foreach ($row in $branches) {
        $name, $protected, $sha = $row -split "`t"
        if ($name -ceq 'main') { continue }
        if (-not $name -or $sha -notmatch '^[0-9a-f]{40}$') {
            throw 'Invalid GitHub branch metadata. Stopping.'
        }

        $target = "$repo/$name"
        if ($protected -eq 'true') { $target += ' (protected)' }
        if (-not $Delete) {
            Write-Output "Would delete $target"
            continue
        }
        if (-not $PSCmdlet.ShouldProcess($target, 'Delete remote branch even if unmerged or associated with an open PR')) {
            continue
        }

        # Run independently of the current checkout and its remote settings.
        if (-not $gitDir) {
            $gitDir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
            & git init --bare --quiet $gitDir
            if ($LASTEXITCODE -ne 0) { throw 'Could not initialize temporary Git repository.' }
        }
        # Reject deletion if the branch moved since the listing.
        $ref = "refs/heads/$name"
        & git -C $gitDir -c credential.helper= -c 'credential.helper=!gh auth git-credential' push "--force-with-lease=${ref}:$sha" $remote ":${ref}"
        if ($LASTEXITCODE -ne 0) {
            $failed += $name
            Write-Warning "Could not delete $name. Check branch restrictions and permissions."
            continue
        }
        Write-Output "Deleted $name"
    }
}
finally {
    if ($gitDir -and (Test-Path -LiteralPath $gitDir)) {
        $resolved = (Resolve-Path -LiteralPath $gitDir).Path
        if ((Split-Path -Parent $resolved) -eq (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).Path.TrimEnd('\') -and
            (Split-Path -Leaf $resolved) -eq (Split-Path -Leaf $gitDir)) {
            Remove-Item -LiteralPath $resolved -Recurse -Force -Confirm:$false
        }
    }
}
if ($failed.Count) { throw "Failed to delete: $($failed -join ', ')" }
