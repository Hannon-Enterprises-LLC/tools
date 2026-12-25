#Requires -Version 5.1
<#
.SYNOPSIS
Transfers six personal GitHub repositories to Hannon-Enterprises-LLC.
.DESCRIPTION
Default mode is read-only. Use -Execute to submit real transfers.
Requires GitHub CLI authentication with source repo administration and
permission to create repositories in the destination organization.
.EXAMPLE
.\Move-HaenllcRepositories.ps1
.EXAMPLE
.\Move-HaenllcRepositories.ps1 -Execute -UpdateLocalRemotes
#>
[CmdletBinding()]
param(
    [switch]$Execute,
    [switch]$UpdateLocalRemotes,
    [string]$LocalRoot = 'C:\working\github',
    [ValidateRange(10,900)]
    [int]$VerificationTimeoutSeconds = 90
)

$ErrorActionPreference = 'Stop'
$SourceOwner = 'patrickhannon'
$TargetOwner = 'Hannon-Enterprises-LLC'
$Repositories = @(
    'com.haenllc.api',
    'com.haenllc.infra',
    'com.haenllc.lib',
    'com.haenllc.domain',
    'com.haenllc.func'
)

function Invoke-GhApi {
    param(
        [Parameter(Mandatory)][string]$Endpoint,
        [ValidateSet('GET','POST')][string]$Method = 'GET',
        [string[]]$Fields = @(),
        [switch]$AllowNotFound
    )
    $errFile = [System.IO.Path]::GetTempFileName()
    try {
        $arguments = @('api','--hostname','github.com','--method',$Method,
            '-H','Accept: application/vnd.github+json',$Endpoint) + $Fields
        # Capture native CLI errors separately from JSON output.
        $ErrorActionPreference = 'Continue'
        $PSNativeCommandUseErrorActionPreference = $false
        $output = & gh @arguments 2> $errFile
        $code = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        $errText = Get-Content -LiteralPath $errFile -Raw
        if ($code -ne 0) {
            if ($AllowNotFound -and $errText -match '\bHTTP 404\b') {
                return $null
            }
            throw "GitHub API $Method $Endpoint failed (exit $code): $errText"
        }
        return (($output -join "`n") | ConvertFrom-Json)
    }
    finally {
        Remove-Item -LiteralPath $errFile -ErrorAction SilentlyContinue
    }
}

function Update-LocalOrigin {
    param([string]$Name)
    $path = Join-Path $LocalRoot $Name
    if (-not (Test-Path -LiteralPath $path -PathType Container)) {
        Write-Warning "Local clone not found: $path"
        return
    }
    $root = & git -C $path rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -ne 0 -or
        [IO.Path]::GetFullPath(($root -join '')).TrimEnd('\','/') -ne
        [IO.Path]::GetFullPath($path).TrimEnd('\','/')) {
        Write-Warning "Not a standalone Git clone: $path"
        return
    }
    $urls = @(& git -C $path config --get-all remote.origin.url)
    if ($LASTEXITCODE -ne 0 -or $urls.Count -ne 1) {
        Write-Warning "Missing or multiple origin URLs for $Name; left unchanged."
        return
    }
    $pushUrls = @(& git -C $path config --get-all remote.origin.pushurl)
    $pushCode = $LASTEXITCODE
    if ($pushCode -eq 0 -or $pushCode -ne 1) {
        Write-Warning "Explicit push URL or config error for $Name; left unchanged."
        return
    }
    $origin = [string]$urls[0]
    $old = [regex]::Escape("$SourceOwner/$Name")
    $new = [regex]::Escape("$TargetOwner/$Name")
    $prefix = '(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)'
    if ($origin -match "^$prefix$new(?:\.git)?/?$") {
        Write-Host "Origin already correct: $Name"
        return
    }
    if ($origin -notmatch "^$prefix$old(?:\.git)?/?$") {
        Write-Warning "Unexpected origin for $Name; left unchanged."
        return
    }
    $replacement = $origin -ireplace $old, "$TargetOwner/$Name"
    & git -C $path remote set-url origin $replacement
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Could not update origin for $Name."
        return
    }
    Write-Host "Origin updated: $Name -> $replacement" -ForegroundColor Green
}

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'GitHub CLI not found. Install with: winget install --id GitHub.cli -e'
}
if ($UpdateLocalRemotes -and -not $Execute) {
    throw '-UpdateLocalRemotes requires -Execute; preview makes no changes.'
}
if ($UpdateLocalRemotes -and -not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw 'Git is required for -UpdateLocalRemotes.'
}

$user = Invoke-GhApi -Endpoint 'user'
if ($user.login -ne $SourceOwner) {
    throw "Authenticated as $($user.login); expected $SourceOwner. Use gh auth switch or gh auth login."
}
Write-Host "Authenticated as $($user.login)"
$org = Invoke-GhApi -Endpoint "orgs/$TargetOwner"
if ($org.login -ne $TargetOwner) { throw 'Unexpected organization response.' }
$membership = Invoke-GhApi -Endpoint "user/memberships/orgs/$TargetOwner"
if ($membership.state -ne 'active') {
    throw "No active membership in $TargetOwner."
}
Write-Host "Organization membership: $($membership.role) (active). GitHub will enforce repository creation policy."

# Preflight EVERY repository before any transfer.
$plan = @()
foreach ($name in $Repositories) {
    $source = Invoke-GhApi -Endpoint "repos/$SourceOwner/$name" -AllowNotFound
    $target = Invoke-GhApi -Endpoint "repos/$TargetOwner/$name" -AllowNotFound

    if ($null -ne $target) {
        # An old source URL may redirect after a successful transfer.
        if ($null -ne $source -and $source.id -eq $target.id -and
            $target.full_name -eq "$TargetOwner/$name" -and
            $source.full_name -eq "$TargetOwner/$name" -and
            $target.private -eq $true) {
            $plan += [pscustomobject]@{ Name=$name; Id=$target.id; Status='Already transferred'; Private=$true }
            continue
        }
        throw "Destination already exists for $name. No transfers started; investigate the conflict."
    }
    if ($null -eq $source -or $source.full_name -ne "$SourceOwner/$name") {
        throw "Source not accessible at $SourceOwner/$name. Check repository access and authentication."
    }
    if (-not $source.permissions.admin) { throw "Administrator access required for $name." }
    if ($source.private -ne $true) {
        throw "Unexpected visibility for $name (expected private). Review before transfer."
    }
    if ($source.archived) { throw "$name is archived; review before transfer." }
    $plan += [pscustomobject]@{ Name=$name; Id=$source.id; Status='Ready'; Private=$true }
}

$plan | Select-Object Name,Status,Private | Format-Table -AutoSize
if (-not $Execute) {
    Write-Host 'Preview only. No transfers or Git remote changes were made.' -ForegroundColor Cyan
    Write-Host 'Re-run with -Execute to transfer. Optionally add -UpdateLocalRemotes.'
    return
}

foreach ($item in $plan) {
    $name = $item.Name
    if ($item.Status -eq 'Already transferred') {
        Write-Host "Skipping already transferred: $name"
    }
    else {
        # Recheck source identity and destination before submission.
        $source = Invoke-GhApi -Endpoint "repos/$SourceOwner/$name"
        $target = Invoke-GhApi -Endpoint "repos/$TargetOwner/$name" -AllowNotFound
        if ($source.id -ne $item.Id -or $source.full_name -ne "$SourceOwner/$name" -or
            $source.private -ne $true -or -not $source.permissions.admin -or
            $null -ne $target) {
            throw "Repository state changed for $name. Stopping; check previous transfers."
        }

        Write-Host "Submitting transfer: $SourceOwner/$name -> $TargetOwner/$name"
        try {
            $null = Invoke-GhApi -Endpoint "repos/$SourceOwner/$name/transfer" -Method POST -Fields @('-f',"new_owner=$TargetOwner")
        }
        catch {
            throw "Transfer request failed or outcome is uncertain for $name. Check GitHub before retrying. $($_.Exception.Message)"
        }

        # Transfers are asynchronous. Do not retry POST or edit local remotes
        # until the destination reports the same repository ID and owner.
        $timer = [Diagnostics.Stopwatch]::StartNew()
        $verified = $false
        do {
            $destination = Invoke-GhApi -Endpoint "repos/$TargetOwner/$name" -AllowNotFound
            if ($null -ne $destination) {
                if ($destination.id -ne $item.Id -or
                    $destination.full_name -ne "$TargetOwner/$name" -or
                    $destination.private -ne $true) {
                    throw "Unexpected repository identity or visibility after transfer of $name. Stop and investigate."
                }
                $verified = $true
                break
            }
            Start-Sleep -Seconds 3
        } while ($timer.Elapsed.TotalSeconds -lt $VerificationTimeoutSeconds)
        if (-not $verified) {
            throw "Transfer of $name was requested but not verified. Check GitHub and token access before retrying; remaining repositories were not submitted."
        }
        $item.Status = 'Transferred'
        Write-Host "Verified: https://github.com/$TargetOwner/$name" -ForegroundColor Green
    }
    if ($UpdateLocalRemotes) {
        Update-LocalOrigin -Name $name
    }
}

$plan | Select-Object Name,Status,Private | Format-Table -AutoSize
Write-Host "Finished. Review organization repository access and CI/CD settings at https://github.com/$TargetOwner."
