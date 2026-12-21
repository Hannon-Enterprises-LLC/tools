
Get-Process -Name "sshd*" -ErrorAction SilentlyContinue | Stop-Process -Force
Set-Service -Name sshd -StartupType Disabled
Disable-NetFirewallRule -Name "OpenSSH-Server-In-TCP"
Get-Service sshd
Get-Process sshd* -ErrorAction SilentlyContinue
Get-WinEvent -LogName "OpenSSH/Operational" -MaxEvents 50 | Format-List TimeCreated, Message

Get-CimInstance Win32_PerfFormattedData_PerfProc_Process |
    Where-Object { $_.Name -notin @('_Total', 'Idle') } |
    Sort-Object PercentProcessorTime -Descending |
    Select-Object -First 15 Name, IDProcess,
        @{Name='CPUPercent';Expression={
            [math]::Round(
                $_.PercentProcessorTime /
                [Environment]::ProcessorCount, 2)
        }} |
    Format-Table -AutoSize