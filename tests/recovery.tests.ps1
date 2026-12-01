$ErrorActionPreference='Stop'
$script:source=Get-Content (Join-Path $PSScriptRoot '../recover-host.ps1') -Raw
function Run-Case($age,$same,$debug,$expected) {
 $script:started=0; $script:closed=0; $script:same=$same; $script:debug=$debug
 $script:fake=[pscustomobject]@{Path=(Join-Path $env:LOCALAPPDATA 'Programs/antigravity/Antigravity.exe');MainWindowHandle=1;MainWindowTitle='Fixture';Id=123;StartTime=[datetime]::Now.AddSeconds(-$age)}
 $script:fake | Add-Member ScriptMethod CloseMainWindow {$script:closed++;return $true}
 $script:fake | Add-Member ScriptMethod WaitForExit {return $true}
 function Get-Process {$script:fake}
 function Test-Path {$script:same}
 function Get-Content {"123:$($script:fake.StartTime.ToFileTimeUtc())"}
 function Get-CimInstance {[pscustomobject]@{ExecutablePath=$script:fake.Path;CommandLine=$(if($script:debug){'Antigravity.exe --remote-debugging-port=1'}else{'Antigravity.exe'})}}
 function Set-Content {}
 function Start-Process {$script:started++}
 & ([scriptblock]::Create($script:source)) | Out-Null
 if($script:started -ne $expected -or $script:closed -ne $expected){throw "Failed age=$age identity=$same debug=$debug"}
}
Run-Case 30 $false $false 1
Run-Case 6 $false $false 0
Run-Case 91 $false $false 0
Run-Case 30 $true $false 0
Run-Case 30 $false $true 0
'PASS: automatic restart; young/old, same identity, existing debug port rejected'
