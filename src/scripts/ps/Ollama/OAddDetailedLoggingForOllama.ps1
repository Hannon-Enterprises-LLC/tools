<#
This script sets up detailed logging for Ollama by configuring environment variables,
removing any existing Ollama LLM library, and starting the Ollama server with debug logging.
nvidia-smi
ollama --version
#>


$env:CUDA_VISIBLE_DEVICES = "GPU-06c62642-1935-94cb-978f-17c6637f374e"
$env:OLLAMA_CONTEXT_LENGTH = "8192"
$env:OLLAMA_DEBUG = "2"
$env:OLLAMA_NUM_PARALLEL = "1"

Remove-Item Env:OLLAMA_LLM_LIBRARY -ErrorAction SilentlyContinue

ollama serve 2>&1 | Tee-Object -FilePath "$env:TEMP\ollama-debug.log"