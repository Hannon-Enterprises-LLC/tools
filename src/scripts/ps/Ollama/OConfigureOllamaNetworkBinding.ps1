[Environment]::SetEnvironmentVariable(
    "OLLAMA_HOST",
    "0.0.0.0:11434",
    "Machine"
)

[Environment]::SetEnvironmentVariable(
    "OLLAMA_HOST",
    "0.0.0.0:11434",
    "User"
)

$env:OLLAMA_HOST = "0.0.0.0:11434"

<#
netstat -ano | findstr :11434
#>