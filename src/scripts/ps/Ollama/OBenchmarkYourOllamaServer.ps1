$body = @{
    model = "qwen3.5:4b"
    messages = @(
        @{
            role = "user"
            content = "Create a C# binary search method."
        }
    )
    think = $false
    stream = $false
    options = @{
        num_ctx = 8192
        num_predict = 512
        temperature = 0.1
    }
} | ConvertTo-Json -Depth 10

$r = Invoke-RestMethod `
    -Uri "http://192.168.1.149:11434/api/chat" `
    -Method Post `
    -ContentType "application/json" `
    -Body $body

[PSCustomObject]@{
    Model = $r.model
    TotalSeconds = $r.total_duration / 1e9
    LoadSeconds = $r.load_duration / 1e9
    InputTokens = $r.prompt_eval_count
    InputTokensPerSecond = [math]::Round(
        $r.prompt_eval_count / ($r.prompt_eval_duration / 1e9), 2
    )
    OutputTokens = $r.eval_count
    OutputTokensPerSecond = [math]::Round(
        $r.eval_count / ($r.eval_duration / 1e9), 2
    )
}

$r.message.content