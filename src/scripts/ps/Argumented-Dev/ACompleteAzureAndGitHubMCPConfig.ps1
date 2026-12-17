# Create VS Code configuration directory
New-Item -ItemType Directory -Path ".vscode" -Force |
    Out-Null

$config = @{
    servers = @{
        azure = @{
            type = "stdio"
            command = "npx"
            args = @(
                "-y"
                "@azure/mcp@3.0.3"
                "server"
                "start"
                "--transport", "stdio"
                "--mode", "single"
                "--read-only"
                "--namespace", "keyvault"
                "--namespace", "cosmos"
                "--namespace", "servicebus"
                "--namespace", "eventhubs"
                "--namespace", "appconfig"
                "--namespace", "storage"
                "--structured-output-mode", "Compact"
                "--disable-proxy-tools"
            )
        }

        github = @{
            type = "http"
            url = "https://api.githubcopilot.com/mcp/"
            headers = @{
                "X-MCP-Readonly" = "true"
                "X-MCP-Toolsets" = "repos,actions,pull_requests"
            }
        }
    }
}

$configPath = ".vscode/mcp.json"

# Preserve existing configuration
if (Test-Path $configPath) {
    Copy-Item $configPath "$configPath.bak" -Force

    $existing = Get-Content $configPath -Raw |
        ConvertFrom-Json -AsHashtable

    if (-not $existing.servers) {
        $existing.servers = @{}
    }

    $existing.servers["azure"] = $config.servers.azure
    $existing.servers["github"] = $config.servers.github

    $config = $existing
}

$config |
    ConvertTo-Json -Depth 20 |
    Set-Content -Path $configPath -Encoding utf8

Write-Host "MCP configuration created:" -ForegroundColor Green
Get-Content $configPath

code $configPath