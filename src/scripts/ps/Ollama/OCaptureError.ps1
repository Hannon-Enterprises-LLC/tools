$body = @{
    model = "qwen3.5:4b"
    messages = @(
        @{
            role = "user"
            content = "Write a simple C# Hello World application."
        }
    )
    stream = $false
    think = $false
    keep_alive = -1
    options = @{
        num_ctx = 8192
        temperature = 0.1
    }
} | ConvertTo-Json -Depth 10

try {
    $response = Invoke-RestMethod `
        -Uri "http://192.168.1.149:11434/api/chat" `
        -Method Post `
        -ContentType "application/json" `
        -Body $body

    $response.message.content

    Write-Host "Total seconds:" `
        ($response.total_duration / 1e9)
}
catch {
    Write-Host "ERROR:" $_.Exception.Message
    Write-Host "DETAILS:" $_.ErrorDetails.Message
}


[PSCustomObject]@{
    Model = $response.model
    TotalSeconds = [math]::Round(
        $response.total_duration / 1e9, 2
    )
    LoadSeconds = [math]::Round(
        $response.load_duration / 1e9, 2
    )
    InputTokens = $response.prompt_eval_count
    OutputTokens = $response.eval_count
    InputTokensPerSecond = [math]::Round(
        $response.prompt_eval_count /
        ($response.prompt_eval_duration / 1e9), 2
    )
    OutputTokensPerSecond = [math]::Round(
        $response.eval_count /
        ($response.eval_duration / 1e9), 2
    )
    StopReason = $response.done_reason
} | Format-List