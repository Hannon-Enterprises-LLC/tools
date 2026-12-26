#Requires -Version 7.0
<#
.SYNOPSIS
    Require reviewed pull requests for the default branches of HAENLLC repositories.
.DESCRIPTION
    Uses the GitHub CLI (gh) and GitHub repository rulesets.
    Preview is the default: only read-only API calls are made until -Apply is supplied.
    A separate, active repository ruleset protects the current default branch, even if renamed.
    Existing unrelated rulesets, classic branch protections and repository settings are untouched.
    Existing matching rulesets are verified, not replaced; conflicts stop execution.
    Requires repository Administration: write permission and a GitHub plan supporting rulesets.
    IMPORTANT: A PR author cannot approve their own PR. Arrange a second eligible reviewer.
    Feature branch naming (feature/*) is a convention; this ruleset does not enforce names.
.EXAMPLE
    .\Set-HaenllcRepositoryProtection.ps1
.EXAMPLE
    .\Set-HaenllcRepositoryProtection.ps1 -Apply
.EXAMPLE
    .\Set-HaenllcRepositoryProtection.ps1 -Apply -RequiredApprovals 2
#>
[CmdletBinding()]
param(
    [switch]$Apply,
    [ValidateRange(1,6)]
    [int]$RequiredApprovals = 1
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$Organization = 'Hannon-Enterprises-LLC'
$Repositories = @('com.haenllc.api', 'com.haenllc.infra')
$RulesetName = 'HAENLLC - Protected Default Branch'
$ApiVersion = '2026-03-10'

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'GitHub CLI not found. Install it using: winget install --id GitHub.cli -e'
}

# GitHub CLI uses its configured authentication or GH_TOKEN. Never echo tokens.
& gh auth status --hostname github.com
if ($LASTEXITCODE -ne 0) {
    throw 'Authenticate first using: gh auth login --hostname github.com'
}

function Invoke-GitHubApi {
    param(
        [Parameter(Mandatory)][string]$Endpoint,
        [ValidateSet('GET','POST')][string]$Method = 'GET',
        [hashtable]$Body
    )
    $cliArgs = @('api', $Endpoint, '--hostname', 'github.com', '--method', $Method,
        '-H', 'Accept: application/vnd.github+json', '-H', "X-GitHub-Api-Version: $ApiVersion")
    if ($Method -eq 'POST') {
        if (-not $Body) { throw 'A JSON body is required for POST.' }
        $json = $Body | ConvertTo-Json -Depth 20 -Compress
        $response = $json | & gh @cliArgs --input -
    } else {
        $response = & gh @cliArgs
    }
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        throw "GitHub API $Method failed for $Endpoint (exit $exitCode). Check repository access, administrator permission, organization SSO and GitHub plan."
    }
    # Preserve arrays, including empty ruleset lists, without flattening them.
    $decoded = ($response -join "`n") | ConvertFrom-Json -AsHashtable -NoEnumerate
    return ,$decoded
}

$DesiredRuleset = @{
    name = $RulesetName
    target = 'branch'
    enforcement = 'active'
    bypass_actors = @()
    conditions = @{
        ref_name = @{
            include = @('~DEFAULT_BRANCH')
            exclude = @()
        }
    }
    rules = @(
        @{ type = 'deletion' }
        @{ type = 'non_fast_forward' }
        @{
            type = 'pull_request'
            parameters = @{
                required_approving_review_count = $RequiredApprovals
                dismiss_stale_reviews_on_push = $true
                require_code_owner_review = $false
                require_last_push_approval = $true
                required_review_thread_resolution = $true
            }
        }
    )
}

function Test-RequiredRuleset {
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Ruleset)

    # Accept additional restrictions, never silently remove or weaken them.
    $refs = $Ruleset['conditions']['ref_name']
    if ($Ruleset['target'] -ne 'branch' -or $Ruleset['enforcement'] -ne 'active') { return $false }
    if (-not $Ruleset.Contains('bypass_actors') -or @($Ruleset['bypass_actors']).Count -ne 0) { return $false }
    if ('~DEFAULT_BRANCH' -notin @($refs['include']) -or @($refs['exclude']).Count -ne 0) { return $false }
    $rules = @($Ruleset['rules'])
    if ('deletion' -notin @($rules | ForEach-Object { $_['type'] })) { return $false }
    if ('non_fast_forward' -notin @($rules | ForEach-Object { $_['type'] })) { return $false }
    $pr = @($rules | Where-Object { $_['type'] -eq 'pull_request' })
    if ($pr.Count -ne 1) { return $false }
    $p = $pr[0]['parameters']
    return (
        [int]$p['required_approving_review_count'] -ge $RequiredApprovals -and
        $p['dismiss_stale_reviews_on_push'] -eq $true -and
        $p['require_last_push_approval'] -eq $true -and
        $p['required_review_thread_resolution'] -eq $true
    )
}

Write-Host "`nHAENLLC GitHub repository protection" -ForegroundColor Cyan
Write-Host "Mode: $(if ($Apply) { 'APPLY' } else { 'PREVIEW (read-only)' })"
Write-Host "Minimum independent approvals: $RequiredApprovals"
Write-Warning 'No bypass actors will be configured. Ensure enough eligible reviewers are available before applying.'
Write-Warning 'Private organization repositories generally require GitHub Team or Enterprise for ruleset enforcement.'
Write-Host 'Other existing rules and CI settings are preserved.'

# Preflight ALL repositories before writing to either.
$Plan = foreach ($repo in $Repositories) {
    $fullName = "$Organization/$repo"
    $base = "repos/$fullName"
    $metadata = Invoke-GitHubApi -Endpoint $base
    if ($metadata['full_name'] -ne $fullName) { throw "Unexpected repository returned for $fullName." }
    if ($metadata['archived'] -eq $true -or $metadata['disabled'] -eq $true) { throw "$fullName is archived or disabled." }
    if ($null -eq $metadata['permissions'] -or $metadata['permissions']['admin'] -ne $true) {
        throw "Administrator access is required for $fullName."
    }
    $branch = $metadata['default_branch']
    if ([string]::IsNullOrWhiteSpace($branch)) { throw "$fullName has no default branch." }
    $branchEncoded = [uri]::EscapeDataString($branch)
    $null = Invoke-GitHubApi -Endpoint "$base/branches/$branchEncoded"
    # GitHub allows at most 75 repository rulesets; request 100 and exclude inherited ones.
    $existing = Invoke-GitHubApi -Endpoint "$base/rulesets?includes_parents=false&per_page=100"
    $matches = @($existing | Where-Object { $_['name'] -eq $RulesetName })
    if ($matches.Count -gt 1) { throw "Multiple rulesets named '$RulesetName' on $fullName. Review manually." }
    $id = $null
    $action = 'Create'
    if ($matches.Count -eq 1) {
        $id = $matches[0]['id']
        $details = Invoke-GitHubApi -Endpoint "$base/rulesets/$id"
        if (-not (Test-RequiredRuleset -Ruleset $details)) {
            throw "Existing ruleset '$RulesetName' on $fullName differs from the requested policy. Review it in Settings > Rules > Rulesets; nothing was overwritten."
        }
        $action = 'Already compliant'
    }
    [pscustomobject]@{
        Repository = $fullName
        DefaultBranch = $branch
        Visibility = $metadata['visibility']
        Action = $action
        RulesetId = $id
    }
}

$Plan | Format-Table Repository,DefaultBranch,Visibility,Action -AutoSize | Out-Host
if (-not $Apply) {
    Write-Host "`nProposed ruleset JSON:" -ForegroundColor Cyan
    $DesiredRuleset | ConvertTo-Json -Depth 20 | Out-Host
    Write-Host 'PREVIEW COMPLETE. No repository settings were changed.' -ForegroundColor Yellow
    Write-Host 'Rerun with -Apply after confirming that independent PR reviewers are available.'
    return
}

foreach ($item in $Plan) {
    $base = "repos/$($item.Repository)"
    $id = $item.RulesetId
    if ($item.Action -eq 'Create') {
        Write-Host "[CREATE] $($item.Repository)" -ForegroundColor Green
        $created = Invoke-GitHubApi -Endpoint "$base/rulesets" -Method POST -Body $DesiredRuleset
        $id = $created['id']
        if (-not $id) { throw "GitHub did not return a ruleset ID for $($item.Repository); inspect the repository before retrying." }
    } else {
        Write-Host "[EXISTS] $($item.Repository)" -ForegroundColor DarkCyan
    }
    $verified = Invoke-GitHubApi -Endpoint "$base/rulesets/$id"
    if (-not (Test-RequiredRuleset -Ruleset $verified)) {
        throw "Ruleset verification failed for $($item.Repository). Inspect Settings > Rules > Rulesets."
    }
    # Confirm that the rule is actually active on the repository's current default branch.
    $metadata = Invoke-GitHubApi -Endpoint $base
    $encoded = [uri]::EscapeDataString($metadata['default_branch'])
    $effective = Invoke-GitHubApi -Endpoint "$base/rules/branches/$encoded"
    $appliedRules = @($effective | Where-Object { $_['ruleset_id'] -eq $id })
    $types = @($appliedRules | ForEach-Object { $_['type'] })
    if ('pull_request' -notin $types -or 'deletion' -notin $types -or 'non_fast_forward' -notin $types) {
        throw "Ruleset saved but enforcement could not be verified for $($item.Repository). Check plan eligibility and repository Rulesets."
    }
    Write-Host "[VERIFIED] $($item.Repository) / $($metadata['default_branch'])" -ForegroundColor Green
    Write-Host "https://github.com/$($item.Repository)/rules/$id"
}

Write-Host "`nCompleted. All requested rulesets verified." -ForegroundColor Green
Write-Host 'Create a feature branch, push it and open a PR. Obtain the required independent approvals before merging.'
