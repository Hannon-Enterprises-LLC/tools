#Requires -Version 5.1
# AzRemoveOldResourceGroups.ps1
# Deletes 14 selected Azure resource groups across two subscriptions.
# Requires Azure CLI (az) and appropriate Azure RBAC permissions.

$ErrorActionPreference = "Stop"

# -------------------------------------------------------
# 1. Subscription configuration
# -------------------------------------------------------

$hannonSubscriptionId = "4aad3aaf-1575-4b1f-8c0d-e9e8c9563f09"
$pocSubscriptionId    = "a07e1329-e13a-4c90-babc-03a38e8d3000"

# -------------------------------------------------------
# 2. Resource groups to delete
# -------------------------------------------------------

$resourceGroups = @(
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "az104_duffy" }
    @{ Subscription = "PoC Subscription"; SubscriptionId = $pocSubscriptionId; Name = "az204-aci-rg" }
    @{ Subscription = "PoC Subscription"; SubscriptionId = $pocSubscriptionId; Name = "az204-redis-rg" }
    @{ Subscription = "PoC Subscription"; SubscriptionId = $pocSubscriptionId; Name = "az204-vault-rg" }
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "bidforservice_functionsgrp" }
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "bidforservice_resource_grp" }
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "bidforservice_vm" }
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "bidforservicesdb" }
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "DefaultResourceGroup-CUS" }
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "DefaultResourceGroup-SCUS" }
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "infra-as-code-pih-rg" }
    @{ Subscription = "Hannon Enterprises LLC"; SubscriptionId = $hannonSubscriptionId; Name = "NetworkWatcherRG" }
    @{ Subscription = "PoC Subscription"; SubscriptionId = $pocSubscriptionId; Name = "NetworkWatcherRG" }
    @{ Subscription = "PoC Subscription"; SubscriptionId = $pocSubscriptionId; Name = "poc-kv-rg" }
)

# -------------------------------------------------------
# 3. Verify Azure CLI installation
# -------------------------------------------------------

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw "Azure CLI is not installed or is not available in PATH."
}

# -------------------------------------------------------
# 4. Authenticate only when necessary
# -------------------------------------------------------

Write-Host "`nChecking Azure authentication..." -ForegroundColor Cyan

az account show --output none 2>$null

if ($LASTEXITCODE -ne 0) {
    Write-Host "Azure login required." -ForegroundColor Yellow

    az login

    if ($LASTEXITCODE -ne 0) {
        throw "Azure authentication failed. Try az login --use-device-code."
    }
}

Write-Host "Azure authentication successful." -ForegroundColor Green

# -------------------------------------------------------
# 5. Validate subscription access
# -------------------------------------------------------

Write-Host "`nValidating subscriptions..." -ForegroundColor Cyan

$subscriptionJson = az account list --all --output json

if ($LASTEXITCODE -ne 0) {
    throw "Unable to retrieve Azure subscriptions."
}

$subscriptions = @($subscriptionJson | ConvertFrom-Json)

$requiredSubscriptionIds = @(
    $hannonSubscriptionId
    $pocSubscriptionId
)

foreach ($subscriptionId in $requiredSubscriptionIds) {

    $matchingSubscriptions = @(
        $subscriptions | Where-Object {
            $_.id -eq $subscriptionId -and
            $_.state -eq "Enabled"
        }
    )

    if ($matchingSubscriptions.Count -ne 1) {
        throw "Subscription unavailable or disabled: $subscriptionId"
    }

    Write-Host "Verified: $($matchingSubscriptions[0].name)" -ForegroundColor Green
}

# -------------------------------------------------------
# 6. Validate resource groups before deletion
# -------------------------------------------------------

Write-Host "`nChecking resource groups..." -ForegroundColor Cyan

$targets = @()
$missingGroups = @()

foreach ($rg in $resourceGroups) {

    $subscriptionId = [string]$rg.SubscriptionId
    $resourceGroupName = [string]$rg.Name

    Write-Host "Checking $resourceGroupName in $($rg.Subscription)..."

    $exists = az group exists `
        --name $resourceGroupName `
        --subscription $subscriptionId `
        --output tsv

    if ($LASTEXITCODE -ne 0) {
        throw "Azure CLI verification failed for $resourceGroupName."
    }

    if ([string]$exists -eq "true") {

        $targets += [pscustomobject]@{
            Subscription   = $rg.Subscription
            SubscriptionId = $subscriptionId
            ResourceGroup  = $resourceGroupName
        }

        Write-Host "  Found" -ForegroundColor Green
    }
    else {
        $missingGroups += "$($rg.Subscription): $resourceGroupName"
        Write-Warning "Resource group not found: $resourceGroupName"
    }
}

# -------------------------------------------------------
# 7. Display deletion preview
# -------------------------------------------------------

Write-Host "`n============================================" -ForegroundColor Yellow
Write-Host "RESOURCE GROUP DELETION PREVIEW" -ForegroundColor Yellow
Write-Host "============================================" -ForegroundColor Yellow

$targets |
    Format-Table Subscription, ResourceGroup -AutoSize

Write-Host "Requested groups: $($resourceGroups.Count)"
Write-Host "Found groups:     $($targets.Count)"
Write-Host "Missing groups:   $($missingGroups.Count)"

if ($missingGroups.Count -gt 0) {
    Write-Host "`nMissing groups:" -ForegroundColor Yellow
    $missingGroups | ForEach-Object { Write-Host " - $_" }
}

if ($targets.Count -eq 0) {
    Write-Host "No resource groups found. Nothing to delete."
    return
}

# -------------------------------------------------------
# 8. Require explicit confirmation
# -------------------------------------------------------

Write-Host "`nWARNING: This permanently deletes resource groups" -ForegroundColor Red
Write-Host "and the Azure resources contained inside them." -ForegroundColor Red

$confirmationText = "DELETE $($targets.Count) RESOURCE GROUPS"

$confirmation = Read-Host "`nType '$confirmationText' to continue"

if ($confirmation -cne $confirmationText) {
    Write-Host "Operation cancelled. No deletions submitted." -ForegroundColor Yellow
    return
}

# -------------------------------------------------------
# 9. Submit deletion requests
# -------------------------------------------------------

Write-Host "`nSubmitting resource group deletions..." -ForegroundColor Cyan

$results = @()

foreach ($target in $targets) {

    Write-Host "`nDeleting $($target.ResourceGroup)..." -ForegroundColor Yellow

    az group delete `
        --name $target.ResourceGroup `
        --subscription $target.SubscriptionId `
        --yes `
        --no-wait

    $status = if ($LASTEXITCODE -eq 0) {
        "Submitted"
    }
    else {
        "Failed"
    }

    $results += [pscustomobject]@{
        Subscription  = $target.Subscription
        ResourceGroup = $target.ResourceGroup
        Status        = $status
    }

    if ($status -eq "Submitted") {
        Write-Host "Deletion submitted." -ForegroundColor Green
    }
    else {
        Write-Warning "Deletion request failed."
    }
}

# -------------------------------------------------------
# 10. Display results
# -------------------------------------------------------

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "DELETION REQUEST SUMMARY" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

$results | Format-Table -AutoSize

$submitted = @($results | Where-Object { $_.Status -eq "Submitted" }).Count
$failed = @($results | Where-Object { $_.Status -eq "Failed" }).Count

Write-Host "Submitted: $submitted"
Write-Host "Failed:    $failed"

Write-Host "`nDeletion requests are asynchronous."
Write-Host "Check the Azure Portal to verify final deletion status."