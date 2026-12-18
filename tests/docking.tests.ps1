$ErrorActionPreference='Stop'
$source=Get-Content (Join-Path $PSScriptRoot '../gemini-native.ps1') -Raw
. ([scriptblock]::Create($source.Substring(0,$source.IndexOf('$lock=[Threading.Mutex]')))) -Action status
function Assert($condition,$message){if(-not $condition){throw $message}}
Assert (Test-ProfileCommand ('chrome --user-data-dir="'+$profile+'" --app=https://gemini.google.com/')) 'Exact profile rejected'
Assert (Test-ProfileCommand ('chrome --user-data-dir "'+$profile+'"')) 'Separate profile argument rejected'
Assert (-not (Test-ProfileCommand ('chrome --user-data-dir="'+$profile+'-other"'))) 'Prefix collision accepted'
Assert (-not (Test-ProfileCommand ('chrome --user-data-dir="'+$profile+'" --type=renderer'))) 'Renderer accepted'
Assert (-not (Test-ProfileCommand 'chrome --app=https://gemini.google.com/')) 'Unrelated Chrome accepted'
Add-Type -AssemblyName System.Windows.Forms
$hostForm=New-Object Windows.Forms.Form
$childForm=New-Object Windows.Forms.Form
$extraForm=New-Object Windows.Forms.Form
$unrelatedForm=New-Object Windows.Forms.Form
$mutex=[Threading.Mutex]::new($false)
try{
    foreach($form in @($hostForm,$childForm,$extraForm,$unrelatedForm)){$form.Show()}
    $hostHandle=$hostForm.Handle; $childHandle=$childForm.Handle; $extraHandle=$extraForm.Handle; $unrelatedHandle=$unrelatedForm.Handle
    $geometry=@{Viewport=800;X=10;Y=20;Width=200;Height=180}
    $record=[pscustomobject]@{handle=$childHandle.ToInt64();processId=$PID;parent=$hostHandle.ToInt64();parentProcessId=$PID;visible=$true;geometry=$geometry;revision='test'}
    $windows=@($childHandle,$extraHandle)
    Sync-DockWindow $record $windows
    Assert ([GuarderDock]::IsWindowVisible($childHandle)) 'Dock hidden'
    Assert ([GuarderDock]::GetOwner($childHandle,-8) -eq $hostHandle) 'Dock owner missing'
    Assert (-not [GuarderDock]::IsWindowVisible($extraHandle)) 'Orphan remained visible'
    Assert ([GuarderDock]::IsWindowVisible($unrelatedHandle)) 'Unrelated window touched'
    [void][GuarderDock]::SetOwner($childHandle,-8,[IntPtr]::Zero)
    [void][GuarderDock]::SetWindowPos($childHandle,[IntPtr]::Zero,600,600,400,300,0x14)
    Sync-DockWindow $record $windows
    Assert ([GuarderDock]::GetOwner($childHandle,-8) -eq $hostHandle) 'Detached window not redocked'
    $rect=New-Object GuarderDock+Rect
    [void][GuarderDock]::GetWindowRect($childHandle,[ref]$rect)
    $slot=Get-Slot $hostHandle $geometry
    Assert ($rect.L -eq $slot.X -and $rect.T -eq $slot.Y) 'Dragged window not positioned'
    $record.visible=$false
    [void][GuarderDock]::SetOwner($childHandle,-8,[IntPtr]::Zero)
    Sync-DockWindow $record $windows
    Assert (-not [GuarderDock]::IsWindowVisible($childHandle)) 'Closed panel left detached window'
    $record.visible=$true
    [void][GuarderDock]::ShowWindow($hostHandle,6)
    Sync-DockWindow $record $windows
    Assert (-not [GuarderDock]::IsWindowVisible($childHandle)) 'Minimized host left dock visible'
    [void][GuarderDock]::ShowWindow($hostHandle,9)
    Sync-DockWindow $record $windows
    Assert ([GuarderDock]::IsWindowVisible($childHandle)) 'Host restore did not restore dock'
    $hostForm.Hide()
    Sync-DockWindow $record $windows
    Assert (-not [GuarderDock]::IsWindowVisible($childHandle)) 'Hidden host left dock visible'
    $hostForm.Show()
    $record.parentProcessId=$PID+1
    Sync-DockWindow $record $windows
    Assert (-not [GuarderDock]::IsWindowVisible($childHandle)) 'Stale parent identity accepted'
    $record.parentProcessId=$PID
    $record.processId=$PID+1
    Sync-DockWindow $record $windows
    Assert (-not [GuarderDock]::IsWindowVisible($childHandle)) 'Stale child identity accepted'
    $record.processId=$PID
    Sync-DockWindow $null $windows
    Assert (-not [GuarderDock]::IsWindowVisible($childHandle)) 'Missing record left window visible'
    # Exercise the actual watcher loop, command handling and controller-exit finally.
    function Read-Record {$record}
    function Save-Record($value) {$script:savedVisible=$value.visible}
    $script:fixtureWindows=$windows
    function Get-PluginWindows {$script:fixtureWindows}
    $script:checks=0
    $controller=New-Object psobject
    $controller | Add-Member ScriptProperty HasExited { $script:checks++; return $script:checks -gt 2 }
    [GuarderDock]::Commands.Enqueue('show '+($geometry|ConvertTo-Json -Compress))
    Watch-Window $controller $mutex
    Assert ($script:savedVisible -eq $true) 'Watcher show command failed'
    Assert (-not [GuarderDock]::IsWindowVisible($childHandle)) 'Controller exit left dock visible'
    Assert (-not [GuarderDock]::IsWindowVisible($extraHandle)) 'Controller exit left orphan visible'
    Assert ([GuarderDock]::IsWindowVisible($unrelatedHandle)) 'Watcher touched unrelated window'
    $hostForm.Close()
    Sync-DockWindow $record $windows
    Assert (-not [GuarderDock]::IsWindowVisible($childHandle)) 'Closed host left window visible'
    'PASS: exact profile isolation; native dock/redock, drag, panel close, host minimize/restore/hide/close, stale identities, missing state, watcher commands and controller exit; unrelated window preserved'
}finally{
    foreach($form in @($childForm,$extraForm,$unrelatedForm,$hostForm)){$form.Dispose()}
    $mutex.Dispose()
}

