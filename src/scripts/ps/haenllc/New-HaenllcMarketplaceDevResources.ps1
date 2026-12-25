#Requires -Version 7.0
<#
.SYNOPSIS
  Provision the HAENLLC marketplace DEV resource group and its 15 resources.
.DESCRIPTION
  Uses Azure CLI (az), not the Az PowerShell module. Preview is the default.
  Apply requires an explicit subscription ID and APIM publisher email.
  Existing resources are reused, not recreated or resized. No deletions.
  See https://learn.microsoft.com/cli/azure/ for Azure CLI command reference.
.EXAMPLE
  .\New-HaenllcMarketplaceDevResources.ps1
.EXAMPLE
  .\New-HaenllcMarketplaceDevResources.ps1 -Apply -SubscriptionId '<subscription-guid>' -PublisherEmail '<your-email>'
.EXAMPLE
  .\New-HaenllcMarketplaceDevResources.ps1 -Apply -SubscriptionId '<subscription-guid>' -PublisherEmail '<your-email>' -ServiceBusSku Standard
#>
[CmdletBinding()]
param(
    [switch]$Apply,
    [string]$SubscriptionId,
    [string]$PublisherEmail,
    [string]$PublisherName = 'Hannon Enterprises LLC',
    [ValidateSet('B1','B2','B3','S1','P0V3','P1V3')]
    [string]$ApiPlanSku = 'B1',
    [ValidateSet('B1','B2','B3','S1')]
    [string]$FunctionPlanSku = 'B1',
    [ValidateSet('Basic','Standard')]
    [string]$ServiceBusSku = 'Basic',
    [ValidateSet('Basic','Standard')]
    [string]$EventHubsSku = 'Basic',
    [ValidateSet('Free','Standard')]
    [string]$AppConfigSku = 'Free',
    [switch]$ConfigureExistingApps
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Handle native exit codes explicitly and consistently in PowerShell 7.
$PSNativeCommandUseErrorActionPreference = $false

$Location = 'westus3'
$RG = 'rg-haenllc-marketplace-dev-wus3-001'
$ApiPlan = 'asp-haenllc-api-dev-wus3-001'
$Api = 'app-haenllc-api-dev-wus3-001'
$Func = 'func-haenllc-sync-dev-wus3-001'
$FuncPlan = 'asp-haenllc-func-dev-wus3-001'
$KV = 'kv-haenllc-dev-wus3-001'
$Storage = 'sthaenllcfuncdevwus3001'
$Cosmos = 'cosmos-haenllc-dev-wus3-001'
$SB = 'sbns-haenllc-dev-wus3-001'
$EH = 'evhns-haenllc-dev-wus3-001'
$VNet = 'vnet-haenllc-dev-wus3-001'
$Log = 'log-haenllc-dev-wus3-001'
$Insights = 'appi-haenllc-api-dev-wus3-001'
$Identity = 'id-haenllc-api-dev-wus3-001'
$AppConfig = 'appcs-haenllc-dev-wus3-001'
$APIM = 'apim-haenllc-dev-wus3-001'

$Tags = @('environment=dev','project=marketplace','organization=haenllc','managed-by=azure-cli')
$Plan = @(
    [pscustomobject]@{Name=$RG;        Type='Resource group';     SKU='West US 3'}
    [pscustomobject]@{Name=$VNet;      Type='Virtual network';    SKU='10.20.0.0/16'}
    [pscustomobject]@{Name=$Log;       Type='Log Analytics';      SKU='PerGB2018'}
    [pscustomobject]@{Name=$Insights;  Type='Application Insights'; SKU='Workspace-based'}
    [pscustomobject]@{Name=$Identity;  Type='Managed identity';   SKU='User-assigned'}
    [pscustomobject]@{Name=$KV;        Type='Key Vault';          SKU='Standard / RBAC'}
    [pscustomobject]@{Name=$Storage;   Type='Storage account';    SKU='Standard_LRS'}
    [pscustomobject]@{Name=$Cosmos;    Type='Cosmos DB';          SKU='NoSQL serverless'}
    [pscustomobject]@{Name=$SB;        Type='Service Bus';        SKU=$ServiceBusSku}
    [pscustomobject]@{Name=$EH;        Type='Event Hubs';         SKU="$EventHubsSku / 1 TU"}
    [pscustomobject]@{Name=$AppConfig; Type='App Configuration';  SKU=$AppConfigSku}
    [pscustomobject]@{Name=$ApiPlan;   Type='App Service plan';   SKU="$ApiPlanSku Linux"}
    [pscustomobject]@{Name=$FuncPlan;  Type='Function plan';      SKU="$FunctionPlanSku Linux dedicated"}
    [pscustomobject]@{Name=$Api;       Type='Web app';            SKU='.NET 10'}
    [pscustomobject]@{Name=$Func;      Type='Function app';       SKU='.NET 10 isolated'}
    [pscustomobject]@{Name=$APIM;      Type='API Management';     SKU='Consumption'}
)

Write-Host "HAENLLC Marketplace DEV - $Location" -ForegroundColor Cyan
$Plan | Format-Table -AutoSize | Out-Host
Write-Warning 'Paid resources will incur charges, including both dedicated plans and the Event Hubs namespace.'
if (-not $Apply) {
    Write-Host 'PREVIEW ONLY. No Azure commands were executed.' -ForegroundColor Yellow
    Write-Host 'To provision, rerun with -Apply -SubscriptionId <guid> -PublisherEmail <email>.'
    return
}

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw 'Azure CLI not found. Install or update Azure CLI and open a new PowerShell 7 session.'
}
$parsedGuid = [guid]::Empty
if (-not [guid]::TryParse($SubscriptionId, [ref]$parsedGuid) -or $parsedGuid -eq [guid]::Empty) {
    throw 'Specify a valid Azure subscription GUID using -SubscriptionId.'
}
if ([string]::IsNullOrWhiteSpace($PublisherEmail)) {
    throw 'Provide -PublisherEmail for API Management.'
}
try { $null = [System.Net.Mail.MailAddress]::new($PublisherEmail) }
catch { throw 'PublisherEmail is not a valid email address.' }

function Invoke-AzCli {
    param(
        [Parameter(Mandatory)][string[]]$Arguments,
        [ValidateSet('none','tsv','json','table')][string]$OutputFormat = 'none'
    )
    # Never print arguments: some resource operations include app settings.
    $result = & az @Arguments --subscription $SubscriptionId --only-show-errors --output $OutputFormat
    if ($LASTEXITCODE -ne 0) {
        throw "Azure CLI failed: $($Arguments[0..([Math]::Min(2,$Arguments.Count-1))] -join ' ') (exit $LASTEXITCODE). Review Azure's error above. No rollback was attempted."
    }
    if ($OutputFormat -ne 'none') { $result }
}

$accountJson = Invoke-AzCli -Arguments @('account','show') -OutputFormat json
$account = ($accountJson -join "`n") | ConvertFrom-Json
if ($account.id -ne $SubscriptionId -or $account.state -ne 'Enabled') {
    throw 'Target subscription is not enabled or does not match the requested ID.'
}
Write-Host "Target subscription: $($account.name) [$SubscriptionId]" -ForegroundColor Cyan
Write-Host "Target resource group: $RG" -ForegroundColor Cyan

# Ensure the required resource providers are registered. This changes subscription
# registration status but does not itself create billable resources.
$Providers = @('Microsoft.Web','Microsoft.Network','Microsoft.Storage','Microsoft.KeyVault',
    'Microsoft.DocumentDB','Microsoft.ServiceBus','Microsoft.EventHub',
    'Microsoft.OperationalInsights','Microsoft.Insights','Microsoft.ManagedIdentity',
    'Microsoft.AppConfiguration','Microsoft.ApiManagement')
foreach ($provider in $Providers) {
    $state = Invoke-AzCli -Arguments @('provider','show','--namespace',$provider,'--query','registrationState') -OutputFormat tsv
    if ($state -ne 'Registered') {
        Write-Host "Registering $provider ..."
        Invoke-AzCli -Arguments @('provider','register','--namespace',$provider,'--wait')
    }
}

# App Insights commands are supplied by this Azure CLI extension.
$extensions = & az extension list --query '[].name' --output tsv --only-show-errors
if ($LASTEXITCODE -ne 0) { throw 'Unable to list Azure CLI extensions.' }
if ($extensions -notcontains 'application-insights') {
    & az extension add --name application-insights --yes --only-show-errors --output none
    if ($LASTEXITCODE -ne 0) { throw 'Unable to install application-insights Azure CLI extension.' }
}

$exists = Invoke-AzCli -Arguments @('group','exists','--name',$RG) -OutputFormat tsv
if ($exists -eq 'true') {
    $groupLocation = Invoke-AzCli -Arguments @('group','show','--name',$RG,'--query','location') -OutputFormat tsv
    if ($groupLocation -ne $Location) { throw "Existing group is in $groupLocation, not $Location. Review before proceeding." }
    Write-Host "[EXISTS] $RG" -ForegroundColor DarkCyan
} else {
    Write-Host "[CREATE] $RG" -ForegroundColor Green
    Invoke-AzCli -Arguments (@('group','create','--name',$RG,'--location',$Location,'--tags') + $Tags)
}

$existingJson = Invoke-AzCli -Arguments @('resource','list','--resource-group',$RG) -OutputFormat json
$script:Existing = @(($existingJson -join "`n") | ConvertFrom-Json)
$script:Created = [System.Collections.Generic.List[string]]::new()

function Ensure-Resource {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][string[]]$CreateArguments
    )
    $found = @($script:Existing | Where-Object { $_.name -eq $Name -and $_.type -eq $Type })
    if ($found.Count -gt 0) {
        if ($found[0].location -ne $Location) {
            throw "Existing $Name has unexpected location: $($found[0].location)."
        }
        Write-Host "[EXISTS] $Name (not modified)" -ForegroundColor DarkCyan
        return
    }
    Write-Host "[CREATE] $Name" -ForegroundColor Green
    Invoke-AzCli -Arguments $CreateArguments
    $script:Created.Add($Name)
}

$groupArgs = @('--resource-group',$RG)
$regionalArgs = $groupArgs + @('--location',$Location)
$tagArgs = @('--tags') + $Tags
$baseId = "/subscriptions/$SubscriptionId/resourceGroups/$RG/providers"
$workspaceId = "$baseId/Microsoft.OperationalInsights/workspaces/$Log"
$identityId = "$baseId/Microsoft.ManagedIdentity/userAssignedIdentities/$Identity"

# 1. Networking (not connected to applications; avoid unexpected networking changes).
Ensure-Resource -Name $VNet -Type 'Microsoft.Network/virtualNetworks' -CreateArguments (
    @('network','vnet','create','--name',$VNet,'--address-prefixes','10.20.0.0/16',
      '--subnet-name','snet-haenllc-app-dev','--subnet-prefixes','10.20.1.0/24') + $regionalArgs + $tagArgs)

# 2. Monitoring and identity.
Ensure-Resource -Name $Log -Type 'Microsoft.OperationalInsights/workspaces' -CreateArguments (
    @('monitor','log-analytics','workspace','create','--workspace-name',$Log,'--sku','PerGB2018') + $regionalArgs + $tagArgs)
Ensure-Resource -Name $Insights -Type 'Microsoft.Insights/components' -CreateArguments (
    @('monitor','app-insights','component','create','--app',$Insights,'--kind','web','--application-type','web',
      '--workspace',$workspaceId) + $regionalArgs + $tagArgs)
Ensure-Resource -Name $Identity -Type 'Microsoft.ManagedIdentity/userAssignedIdentities' -CreateArguments (
    @('identity','create','--name',$Identity) + $regionalArgs + $tagArgs)

# 3. Secrets and storage. Shared-key access remains enabled for default Functions host storage.
# Key Vault purge protection is irreversible until its retention period expires.
Ensure-Resource -Name $KV -Type 'Microsoft.KeyVault/vaults' -CreateArguments (
    @('keyvault','create','--name',$KV,'--sku','standard','--enable-rbac-authorization','true',
      '--enable-purge-protection','true','--retention-days','7') + $regionalArgs + $tagArgs)
Ensure-Resource -Name $Storage -Type 'Microsoft.Storage/storageAccounts' -CreateArguments (
    @('storage','account','create','--name',$Storage,'--sku','Standard_LRS','--kind','StorageV2',
      '--https-only','true','--min-tls-version','TLS1_2','--allow-blob-public-access','false') + $regionalArgs + $tagArgs)

# 4. Application data and messaging. Users/apps must receive appropriate data-plane roles later.
Ensure-Resource -Name $Cosmos -Type 'Microsoft.DocumentDB/databaseAccounts' -CreateArguments (
    @('cosmosdb','create','--name',$Cosmos,'--kind','GlobalDocumentDB','--capabilities','EnableServerless',
      '--locations',"regionName=$Location",'failoverPriority=0','isZoneRedundant=False',
      '--disable-local-auth','true') + $groupArgs + $tagArgs)
Ensure-Resource -Name $SB -Type 'Microsoft.ServiceBus/namespaces' -CreateArguments (
    @('servicebus','namespace','create','--name',$SB,'--sku',$ServiceBusSku,'--minimum-tls-version','1.2',
      '--disable-local-auth','true') + $regionalArgs + $tagArgs)
Ensure-Resource -Name $EH -Type 'Microsoft.EventHub/namespaces' -CreateArguments (
    @('eventhubs','namespace','create','--name',$EH,'--sku',$EventHubsSku,'--capacity','1',
      '--minimum-tls-version','1.2','--disable-local-auth','true') + $regionalArgs + $tagArgs)
Ensure-Resource -Name $AppConfig -Type 'Microsoft.AppConfiguration/configurationStores' -CreateArguments (
    @('appconfig','create','--name',$AppConfig,'--sku',$AppConfigSku,'--disable-local-auth','true') + $regionalArgs + $tagArgs)

# 5. Separate named, dedicated Linux hosting plans.
Ensure-Resource -Name $ApiPlan -Type 'Microsoft.Web/serverfarms' -CreateArguments (
    @('appservice','plan','create','--name',$ApiPlan,'--sku',$ApiPlanSku,'--is-linux') + $regionalArgs + $tagArgs)
Ensure-Resource -Name $FuncPlan -Type 'Microsoft.Web/serverfarms' -CreateArguments (
    @('functionapp','plan','create','--name',$FuncPlan,'--sku',$FunctionPlanSku,'--is-linux','true','--number-of-workers','1') + $regionalArgs + $tagArgs)

# 6. Application hosts. These commands create empty hosts, not deployment artifacts.
Ensure-Resource -Name $Api -Type 'Microsoft.Web/sites' -CreateArguments (
    @('webapp','create','--name',$Api,'--plan',$ApiPlan,'--runtime','DOTNETCORE:10.0',
      '--assign-identity',$identityId) + $groupArgs + $tagArgs)
if ($script:Created.Contains($Api) -or $ConfigureExistingApps) {
    Invoke-AzCli -Arguments (@('webapp','update','--name',$Api,'--https-only','true') + $groupArgs)
    Invoke-AzCli -Arguments (@('webapp','config','set','--name',$Api,'--min-tls-version','1.2','--always-on','true','--ftps-state','Disabled') + $groupArgs)
    if ($ConfigureExistingApps -and -not $script:Created.Contains($Api)) {
        Invoke-AzCli -Arguments (@('webapp','identity','assign','--name',$Api,'--identities',$identityId) + $groupArgs)
    }
    $insightsConnection = Invoke-AzCli -Arguments (@('monitor','app-insights','component','show','--app',$Insights,
        '--query','connectionString || ConnectionString') + $groupArgs) -OutputFormat tsv
    if ([string]::IsNullOrWhiteSpace($insightsConnection)) { throw 'Application Insights connection string unavailable.' }
    $identityClientId = Invoke-AzCli -Arguments (@('identity','show','--name',$Identity,'--query','clientId') + $groupArgs) -OutputFormat tsv
    Invoke-AzCli -Arguments (@('webapp','config','appsettings','set','--name',$Api,'--settings',
        "APPLICATIONINSIGHTS_CONNECTION_STRING=$insightsConnection","AZURE_CLIENT_ID=$identityClientId",
        'ASPNETCORE_ENVIRONMENT=Development') + $groupArgs)
}

Ensure-Resource -Name $Func -Type 'Microsoft.Web/sites' -CreateArguments (
    @('functionapp','create','--name',$Func,'--plan',$FuncPlan,'--storage-account',$Storage,
      '--os-type','Linux','--runtime','dotnet-isolated','--runtime-version','10.0',
      '--functions-version','4','--app-insights',$Insights) + $groupArgs + $tagArgs)
if ($script:Created.Contains($Func) -or $ConfigureExistingApps) {
    Invoke-AzCli -Arguments (@('functionapp','update','--name',$Func,'--https-only','true') + $groupArgs)
    Invoke-AzCli -Arguments (@('functionapp','config','set','--name',$Func,'--min-tls-version','1.2','--always-on','true','--ftps-state','Disabled') + $groupArgs)
    # No shared user-assigned API identity: Functions gets its own system identity.
    Invoke-AzCli -Arguments (@('functionapp','identity','assign','--name',$Func) + $groupArgs)
}

# 7. API gateway. API imports and authentication policies are not created here.
Ensure-Resource -Name $APIM -Type 'Microsoft.ApiManagement/service' -CreateArguments (
    @('apim','create','--name',$APIM,'--sku-name','Consumption','--publisher-name',$PublisherName,'--publisher-email',$PublisherEmail) + $regionalArgs + $tagArgs)

Write-Host "`nProvisioning complete. Created $($script:Created.Count) of 15 requested resources during this run." -ForegroundColor Green
Invoke-AzCli -Arguments (@('resource','list','--query','[].{Name:name,Type:type,Location:location}') + $groupArgs) -OutputFormat table | Out-Host
Write-Host "Portal: https://portal.azure.com/#resource/subscriptions/$SubscriptionId/resourceGroups/$RG/overview"
Write-Warning 'Next: assign least-privilege data roles, create data/queue/event entities, configure networking and deploy code. Existing resources are not validated for SKU/runtime or reconfigured unless specifically requested.'
