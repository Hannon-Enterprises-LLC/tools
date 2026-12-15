#Requires -Version 5.1
<#
.SYNOPSIS
Adds or explicitly rotates Azure Key Vault secrets using masked input.
.EXAMPLE
.\Add-KeyVaultSecrets.ps1 -SecretNames WALMART-CLIENT-ID,WALMART-CLIENT-SECRET
.EXAMPLE
.\Add-KeyVaultSecrets.ps1 -VaultName kv-hel-ecom-dev-scus -SecretNames WALMART-CLIENT-SECRET -UpdateExisting
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateNotNullOrEmpty()]
    [string]$VaultName = 'kv-hel-ecom-dev-scus',
    [string]$SubscriptionId,
    [string[]]$SecretNames,
    [string]$ContentType,
    [switch]$UpdateExisting
)
$ErrorActionPreference = 'Stop'
if (-not $SecretNames) {
    $SecretNames = (Read-Host 'Enter secret names separated by commas').Split(',')
}
$SecretNames = @($SecretNames | ForEach-Object { $_.Trim() } | Select-Object -Unique)
foreach ($name in $SecretNames) {
    if ($name -notmatch '^[A-Za-z0-9-]{1,127}$') {
        throw "Invalid secret name '$name'. Use letters, numbers and hyphens only (1-127 characters)."
    }
}
if ($WhatIfPreference) {
    foreach ($name in $SecretNames) {
        [void]$PSCmdlet.ShouldProcess("$VaultName/$name", 'Create secret or update if explicitly allowed')
    }
    return
}
foreach ($module in @('Az.Accounts', 'Az.KeyVault')) {
    if (-not (Get-Module -ListAvailable -Name $module)) {
        throw "Missing $module. Run Install-Module $module -Scope CurrentUser."
    }
    Import-Module $module
}
if (-not (Get-AzContext)) { Connect-AzAccount | Out-Null }
if ($SubscriptionId) { Set-AzContext -Subscription $SubscriptionId | Out-Null }
$context = Get-AzContext
Write-Host "Subscription: $($context.Subscription.Name) ($($context.Subscription.Id))"
Write-Host "Vault: $VaultName"
# Listing metadata also verifies data-plane access. Fail closed if access fails.
try {
    $existing = @(Get-AzKeyVaultSecret -VaultName $VaultName -ErrorAction Stop | ForEach-Object { $_.Name })
} catch {
    throw "Cannot list secrets in '$VaultName'. Check Key Vault RBAC and firewall/private endpoint access. $($_.Exception.Message)"
}
foreach ($name in $SecretNames) {
    $exists = $existing -contains $name
    if ($exists -and -not $UpdateExisting) {
        Write-Warning "Skipping existing secret '$name'. Use -UpdateExisting to create a new version."
        continue
    }
    $action = if ($exists) { 'Create new secret version' } else { 'Create secret' }
    if (-not $PSCmdlet.ShouldProcess("$VaultName/$name", $action)) { continue }
    $value = Read-Host "Enter value for $name" -AsSecureString
    try {
        if ($value.Length -eq 0) { throw "Empty secret value for '$name'." }
        $params = @{ VaultName = $VaultName; Name = $name; SecretValue = $value; ErrorAction = 'Stop' }
        if ($ContentType) { $params.ContentType = $ContentType }
        Set-AzKeyVaultSecret @params | Out-Null
        Write-Host "Saved: $name" -ForegroundColor Green
        $existing += $name
    } finally {
        $value.Dispose()
        Remove-Variable value, params -ErrorAction SilentlyContinue
    }
}
