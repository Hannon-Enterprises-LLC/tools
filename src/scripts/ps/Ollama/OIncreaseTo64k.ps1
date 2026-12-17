@"
FROM qwen2.5-coder:14b

PARAMETER num_ctx 65536
PARAMETER temperature 0.1
PARAMETER num_predict 8192
"@ | Set-Content -Path Modelfile-64k -Encoding ASCII

ollama create qwen2.5-coder:14b-64k -f Modelfile-64k
<#
ollama run qwen2.5-coder:14b-64k
ollama run qwen3.5:4b
qwen2.5-coder:14b-64k may not work as reliably with VS Code agent tools. We recommend qwen3.5:4b for strong
er coding and tool use.
Get-Content "$env:LOCALAPPDATA\Ollama\server.log" -Tail 50
#>

[Environment]::SetEnvironmentVariable(
    "OLLAMA_KEEP_ALIVE",
    "-1",
    "Machine"
)
<#
Invoke-RestMethod `
    -Uri "http://192.168.1.149:11434/api/tags" |
    Select-Object -ExpandProperty models |
    Select-Object name, size
#>