$script = Join-Path $PSScriptRoot 'maintenance.ps1'
$argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', ('"' + $script + '"'))
try {
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -ErrorAction Stop | Out-Null
} catch {
    Write-Host ''
    Write-Host 'Elevation cancelled or failed: ' -ForegroundColor Red -NoNewline
    Write-Host $_.Exception.Message
    Write-Host ''
    Write-Host 'Falling back to normal run...' -ForegroundColor Yellow
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script
}
