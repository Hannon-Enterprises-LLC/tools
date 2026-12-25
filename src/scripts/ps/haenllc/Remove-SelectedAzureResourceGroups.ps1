#Requires -Modules Az.Accounts, Az.Resources

$ErrorActionPreference = "Stop"

$subscriptionName = "Hannon Enterprises LLC"

$resourceGroups = @(
    "az104_duffy"
    "rg-foundry-dev-eastus"
    "rg-haenllc-app-dev-scus"
    "rg-hannon-aks-dev"
    "rg-hannon-enterprises-dev-001"
    "rg-hel-ecommerce-dev-scus"
    "rg-hel-terraform-shared-scus"
    "rg-patrick-ai-lab-eastus2us"
    "rg-us-hannonenterprisesllc-api-dev-scus"
    "rg_hannon_enterprises_llc"
)

# 1. Authenticate to Azure
Connect-AzAccount

# 2. Resolve subscription
$subscriptions = @(
Get-AzSubscription |
        Where-Object { $_.Name -eq $subscriptionName }
)

if ($subscriptions.Count -ne 1) {
    throw "Expected exactly one subscription named '$subscriptionName'. Found $($subscriptions.Count)."
}

$subscription = $subscriptions[0]
Set-AzContext -SubscriptionId $subscription.Id | Out-Null

Write-Host "`nSubscription: $($subscription.Name)"
Write-Host "Subscription ID: $($subscription.Id)" -ForegroundColor Cyan

# 3. Check resource groups
$existingGroups = @()

foreach ($name in $resourceGroups) {
    $rg = Get-AzResourceGroup -Name $name -ErrorAction SilentlyContinue

    if ($null -ne $rg) {
        $existingGroups += $rg
    }
    else {
        Write-Warning "Not found: $name"
    }
}

if ($existingGroups.Count -eq 0) {
    Write-Host "No matching resource groups found."
    return
}

# 4. Preview deletion targets
Write-Host "`nResource groups to DELETE:" -ForegroundColor Yellow

$existingGroups |
        Select-Object ResourceGroupName, Location |
        Format-Table -AutoSize

Write-Warning "Deleting a resource group deletes all resources inside it."
Write-Warning "This operation can cause permanent data loss."

# 5. Require explicit confirmation
$confirmation = Read-Host "Type DELETE to permanently remove these $($existingGroups.Count) resource groups"

if ($confirmation -cne "DELETE") {
    Write-Host "Operation cancelled. No deletions submitted."
    return
}

# 6. Submit deletions
foreach ($rg in $existingGroups) {
    $name = $rg.ResourceGroupName

    try {
        Write-Host "Deleting: $name" -ForegroundColor Yellow

        Remove-AzResourceGroup `
            -Name $name `
            -Force `
            -ErrorAction Stop

        Write-Host "Deletion completed: $name" -ForegroundColor Green
    }
    catch {
        Write-Warning "Deletion failed for ${name}: $($_.Exception.Message)"
    }
}

Write-Host "`nDeletion processing finished." -ForegroundColor Cyan