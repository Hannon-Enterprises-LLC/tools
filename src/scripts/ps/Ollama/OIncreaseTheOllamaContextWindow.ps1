@"
FROM qwen2.5-coder:14b
PARAMETER num_ctx 32768
PARAMETER temperature 0.1
"@ | Set-Content -Path Modelfile -Encoding ASCII

ollama create qwen-coder-14b-32k -f Modelfile