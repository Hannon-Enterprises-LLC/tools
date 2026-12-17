# Set machine-level configuration
[Environment]::SetEnvironmentVariable(
    "OLLAMA_CONTEXT_LENGTH", "65536", "Machine"
)

# Set user-level configuration
[Environment]::SetEnvironmentVariable(
    "OLLAMA_CONTEXT_LENGTH", "65536", "User"
)

# Set current PowerShell session
$env:OLLAMA_CONTEXT_LENGTH = "65536"


[Environment]::GetEnvironmentVariable(
    "OLLAMA_CONTEXT_LENGTH", "Machine"
)

ollama run qwen3.5:4b --keepalive=-1 --think=false