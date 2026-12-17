$settings = @{
    OLLAMA_CONTEXT_LENGTH    = "32768"
    OLLAMA_NUM_PARALLEL      = "1"
    OLLAMA_MAX_LOADED_MODELS = "1"
    OLLAMA_FLASH_ATTENTION   = "1"
    OLLAMA_KV_CACHE_TYPE     = "q8_0"
    OLLAMA_KEEP_ALIVE        = "24h"
}

foreach ($setting in $settings.GetEnumerator()) {
    [Environment]::SetEnvironmentVariable(
        $setting.Key,
        $setting.Value,
        "Machine"
    )

    Write-Host "$($setting.Key) = $($setting.Value)"
}