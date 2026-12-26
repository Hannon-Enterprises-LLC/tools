az account set --subscription "Hannon Enterprises LLC"


az lock list `
    --resource-group "rg_hannon_enterprises_llc" `
    --query "[].{Name:name, Level:level, ID:id}" `
    --output table

az lock delete `
    --name "YOUR_LOCK_NAME" `
    --resource-group "rg_hannon_enterprises_llc"

az storagesync sync-group list `
    --resource-group "az104_duffy" `
    --storage-sync-service "test" `
    --output table

# A storage sync service can only be deleted once all of its sync groups are gone,
# so remove them first (MgmtDeletionDependency otherwise).
az storagesync sync-group delete `
    --resource-group "az104_duffy" `
    --storage-sync-service "test" `
    --name "testsync"

az storagesync delete `
    --resource-group "az104_duffy" `
    --name "test"