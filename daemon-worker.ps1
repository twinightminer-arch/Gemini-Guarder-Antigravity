[CmdletBinding()]
param([Parameter(Mandatory)][string]$Node,[string]$FFmpeg,[string]$FFprobe)
$ErrorActionPreference='Stop'
if ($FFmpeg) { $env:GUARDER_FFMPEG=$FFmpeg }
if ($FFprobe) { $env:GUARDER_FFPROBE=$FFprobe }
$root=Join-Path $env:LOCALAPPDATA 'Guarder-Antigravity'
$stop=Join-Path $root 'stop'
$runner=Join-Path $PSScriptRoot 'run.mjs'
New-Item -Path $root -ItemType Directory -Force | Out-Null
while (-not (Test-Path -LiteralPath $stop)) {
    # If only the PowerShell parent exited, adopt its surviving local worker.
    $existing = Get-CimInstance Win32_Process -Filter "Name='node.exe'" | Where-Object {
        $_.ExecutablePath -eq $Node -and $_.CommandLine -and
        $_.CommandLine.TrimEnd().EndsWith((' "' + $runner + '"'),[StringComparison]::OrdinalIgnoreCase)
    } | Select-Object -First 1
    if ($existing) {
        Wait-Process -Id $existing.ProcessId -ErrorAction SilentlyContinue
        continue
    }
    $process=Start-Process -FilePath $Node -ArgumentList ('"' + $runner + '"') -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $root 'runner.log') -RedirectStandardError (Join-Path $root 'runner-error.log')
    Set-Content -LiteralPath (Join-Path $root 'launcher.pid') -Value $process.Id
    $process.WaitForExit()
    if (-not (Test-Path -LiteralPath $stop)) { Start-Sleep -Seconds 3 }
}
