# Validate prerequisites
dotnet --version
node --version
npm --version
az --version
gh --version

# Authenticate to Azure
az login

# Verify Azure subscription
az account show --output table

# Verify Key Vault access
az keyvault list --output table

# Verify GitHub authentication
gh auth status

# Verify repository access
gh repo view Hannon-Enterprises-LLC/us-hannonenterprisesllc-api

# Validate Azure MCP
npx -y @azure/mcp@latest server start --help