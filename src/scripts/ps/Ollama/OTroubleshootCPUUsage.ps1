<#
nvidia-smi
Get-ChildItem Env: |    Where-Object {        $_.Name -match "OLLAMA|CUDA|GGML"    } |    Format-Table Name, Value -AutoSize
nvidia-smi --query-gpu=name,uuid,memory.total,memory.free,driver_version --format=csv
#>
#1. Test GPU acceleration independently of Copilot

<#
ollama stop qwen2.5-coder:14b

$body = @{
    model = "qwen2.5-coder:14b"
    prompt = "Explain dependency injection in C#."
    stream = $false
    keep_alive = -1
    options = @{
        num_ctx = 8192
        num_predict = 100
    }
} | ConvertTo-Json -Depth 5

Invoke-RestMethod `
    -Uri "http://localhost:11434/api/generate" `
    -Method Post `
    -ContentType "application/json" `
    -Body $body

ollama ps
nvidia-smi
#>
$env:CUDA_VISIBLE_DEVICES = "0"
$env:OLLAMA_CONTEXT_LENGTH = "8192"
$env:OLLAMA_FLASH_ATTENTION = "0"
$env:OLLAMA_KV_CACHE_TYPE = "f16"
$env:OLLAMA_DEBUG = "1"

ollama serve 2>&1 | Tee-Object -FilePath "$env:TEMP\ollama-debug.log"

<#
    Patrick, this log identifies the underlying problem: Ollama is failing to discover your NVIDIA GPU during startup.
#>
#1. Check if Ollama's CUDA libraries are installed
$lib = "$env:LOCALAPPDATA\Programs\Ollama\lib\ollama"
Get-ChildItem $lib -Directory
Get-ChildItem $lib -Recurse -Filter "*cuda*.dll" |
    Select-Object FullName

<#3. Try explicitly selecting CUDA 12#>

$env:OLLAMA_LLM_LIBRARY = "cuda_v12"
Remove-Item Env:CUDA_VISIBLE_DEVICES -ErrorAction SilentlyContinue

$env:OLLAMA_CONTEXT_LENGTH = "8192"
$env:OLLAMA_FLASH_ATTENTION = "0"
$env:OLLAMA_KV_CACHE_TYPE = "f16"
$env:OLLAMA_DEBUG = "2"

ollama serve 2>&1 |
    Tee-Object -FilePath "$env:TEMP\ollama-debug.log"


ollama --version

Get-Command ollama |
    Select-Object Source

Get-Content "$env:TEMP\ollama-debug.log" |
    Select-String -Pattern `
    "cuda|failed|stderr|exit status|nvcuda|ggml"


$lib = "$env:LOCALAPPDATA\Programs\Ollama\lib\ollama"

Get-ChildItem $lib -Directory

Get-ChildItem $lib -Recurse -Filter "*cuda*.dll" |
    Select-Object FullName

Test-Path "$env:WINDIR\System32\nvcuda.dll"

ollama --version

Get-Content "$env:TEMP\ollama-debug.log" |
    Select-String -Pattern `
    "discovery|exit|backend|library|vram|inference|device|error"

#1. Verify the CUDA 12 library exists
$lib = "$env:LOCALAPPDATA\Programs\Ollama\lib\ollama"

Test-Path "$lib\cuda_v12\ggml-cuda.dll"

Get-ChildItem $lib -Directory |
    Select-Object Name

<#
Patrick, we've found a likely root cause. Your cuda_v12 directory exists, but the essential ggml-cuda.dll file is missing.
#>


#C:\Users\Administrator\AppData\Local\Temp\OllamaSetup.exe
Get-ChildItem "$lib\cuda_v12" -Force |
    Select-Object Name, Length, LastWriteTime
#2. Reinstall Ollama DONE
    $installer = "$env:TEMP\OllamaSetup.exe"


Invoke-WebRequest `
    -Uri "https://ollama.com/download/OllamaSetup.exe" `
    -OutFile $installer

Start-Process -FilePath $installer -Wait

$installer = "D:\temp\OllamaSetup.exe"

Start-Process -FilePath $installer -Wait

#3. Verify the repair done

$lib = "$env:LOCALAPPDATA\Programs\Ollama\lib\ollama"

Test-Path "$lib\cuda_v12\ggml-cuda.dll"

<#
Excellent, Patrick! The missing CUDA DLL has been restored.
The True result confirms that Ollama's CUDA 12 backend is now installed.
Excellent, Patrick! The missing CUDA DLL has been restored.
The True result confirms that Ollama's CUDA 12 backend is now installed.
1. Start Ollama with clean GPU settings
#>

#1. Start Ollama with clean GPU settings done
Remove-Item Env:OLLAMA_LLM_LIBRARY -ErrorAction SilentlyContinue
Remove-Item Env:CUDA_VISIBLE_DEVICES -ErrorAction SilentlyContinue

$env:OLLAMA_VULKAN = "false"
$env:OLLAMA_CONTEXT_LENGTH = "8192"
$env:OLLAMA_DEBUG = "1"

ollama serve
#Test GPU acceleration
ollama run qwen2.5-coder:14b "Explain dependency injection in C#."

ollama ps

nvidia-smi

#C: 7.19 giga-bytes

#1. Configure the model directory
$modelsPath = "D:\Ollama\Models"

New-Item -ItemType Directory -Path $modelsPath -Force

# Set permanently at system level
[Environment]::SetEnvironmentVariable(
    "OLLAMA_MODELS",
    $modelsPath,
    "Machine"
)

# Set for the current PowerShell session
$env:OLLAMA_MODELS = $modelsPath

#3. Run your model2.
$env:OLLAMA_MODELS = "D:\Ollama\Models"

ollama serve
#run the model 
ollama run qwen2.5-coder:14b "Explain dependency injection in C#."

ollama ps

nvidia-smi

<#
ollama run qwen2.5-coder:14b "Explain dependency injection in C#."
Error: 500 Internal Server Error: llama-server process has terminated: exit status 0xc0000409: The system detected an overrun of a stack-based buffer in this application. This overrun could potentially allow a malicious user to gain control of this application.: CUDA error
CUDA error: too many resources requested for launch
#>

$env:GGML_CUDA_DISABLE_FUSION = "1"
$env:OLLAMA_MODELS = "D:\Ollama\Models"
$env:OLLAMA_LLM_LIBRARY = "cuda_v12"
$env:OLLAMA_VULKAN = "false"
$env:OLLAMA_FLASH_ATTENTION = "0"
$env:OLLAMA_KV_CACHE_TYPE = "f16"
$env:OLLAMA_CONTEXT_LENGTH = "8192"
$env:OLLAMA_NUM_PARALLEL = "1"
$env:OLLAMA_DEBUG = "1"

ollama serve

ollama run qwen2.5-coder:14b "Explain dependency injection in C#."

ollama ps

nvidia-smi

#3. If it works, make the workaround permanent
[Environment]::SetEnvironmentVariable(
    "GGML_CUDA_DISABLE_FUSION",
    "1",
    "Machine"
)

#1. Increase Ollama's context window

$env:GGML_CUDA_DISABLE_FUSION = "1"
$env:OLLAMA_MODELS = "D:\Ollama\Models"
$env:OLLAMA_LLM_LIBRARY = "cuda_v12"
$env:OLLAMA_VULKAN = "false"
$env:OLLAMA_FLASH_ATTENTION = "0"
$env:OLLAMA_KV_CACHE_TYPE = "f16"
$env:OLLAMA_CONTEXT_LENGTH = "32768"
$env:OLLAMA_NUM_PARALLEL = "1"
$env:OLLAMA_KEEP_ALIVE = "-1"

ollama serve

#Verify GPU allocation
ollama ps
nvidia-smi