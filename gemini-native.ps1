param([ValidateSet('show','hide','status','watch')][string]$Action,[int]$Viewport=0,[int]$X=0,[int]$Y=0,[int]$Width=0,[int]$Height=0,[int]$ControllerPid=0)
$ErrorActionPreference='Stop'
$profile=Join-Path $env:LOCALAPPDATA 'Guarder-Antigravity/GeminiBrowser'
$path=Join-Path $env:LOCALAPPDATA 'Guarder-Antigravity/gemini-window.json'
Add-Type @'
using System;
using System.Collections.Concurrent;
using System.Threading;
using System.Runtime.InteropServices;
public static class GuarderDock {
 public delegate bool EnumCallback(IntPtr h, IntPtr data);
 [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback callback,IntPtr data);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,System.Text.StringBuilder text,int size);
 public static IntPtr[] BrowserWindows(uint[] ids) {
     var windows = new System.Collections.Generic.List<IntPtr>();
     EnumWindows((h,data) => {
         uint pid; GetWindowThreadProcessId(h,out pid);
         var name = new System.Text.StringBuilder(256);
         if (Array.IndexOf(ids,pid) >= 0 && GetClassName(h,name,256) > 0 && name.ToString() == "Chrome_WidgetWin_1") windows.Add(h);
         return true;
     },IntPtr.Zero);
     return windows.ToArray();
 }
 public static readonly ConcurrentQueue<string> Commands = new ConcurrentQueue<string>();
 public static readonly AutoResetEvent CommandReady = new AutoResetEvent(false);
 public static void ReadCommands() {
     new Thread(() => {
         string line;
         while ((line = Console.ReadLine()) != null) { Commands.Enqueue(line); CommandReady.Set(); }
     }) { IsBackground = true }.Start();
 }
 [StructLayout(LayoutKind.Sequential)] public struct Rect { public int L,T,R,B; }
 [StructLayout(LayoutKind.Sequential)] public struct Point { public int X,Y; }
 [StructLayout(LayoutKind.Sequential)] struct GuiInfo {
     public int Size, Flags;
     public IntPtr Active, Focus, Capture, MenuOwner, MoveSize, Caret;
     public Rect CaretRect;
 }
 [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint thread,ref GuiInfo info);
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out Rect r);
 [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
 [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
 [DllImport("user32.dll")] static extern IntPtr GetSystemMenu(IntPtr h,bool revert);
 [DllImport("user32.dll")] static extern uint EnableMenuItem(IntPtr menu,uint item,uint flags);
 [DllImport("user32.dll")] static extern bool DrawMenuBar(IntPtr h);
 [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h,out Rect r);
 [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h,ref Point p);
 [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int mode);
 [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h,System.Text.StringBuilder text,int size);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
 [DllImport("user32.dll",EntryPoint="SetWindowLongPtrW")] public static extern IntPtr SetOwner(IntPtr h,int index,IntPtr owner);
 [DllImport("user32.dll",EntryPoint="GetWindowLongPtrW")] public static extern IntPtr GetOwner(IntPtr h,int index);
 [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h,IntPtr after,int x,int y,int w,int height,uint flags);
 public static bool MovingOrSizing(IntPtr h) {
     uint pid;
     uint thread = GetWindowThreadProcessId(h,out pid);
     var info = new GuiInfo { Size = Marshal.SizeOf(typeof(GuiInfo)) };
     return thread != 0 && GetGUIThreadInfo(thread,ref info) && info.MoveSize == h;
 }
 public static bool ConfigureFrame(IntPtr h,bool docked) {
     const int minimizeBox = 0x20000, appWindow = 0x40000, toolWindow = 0x80;
     int style = unchecked((int)GetOwner(h,-16).ToInt64());
     int extended = unchecked((int)GetOwner(h,-20).ToInt64());
     int desired = docked ? style & ~minimizeBox : style | minimizeBox;
     int desiredExtended = (extended & ~appWindow) | toolWindow;
     if (style != desired) SetOwner(h,-16,new IntPtr(desired));
     if (extended != desiredExtended) SetOwner(h,-20,new IntPtr(desiredExtended));
     IntPtr menu = GetSystemMenu(h,false);
     if (menu != IntPtr.Zero) EnableMenuItem(menu,0xF020,docked ? 1u : 0u);
     DrawMenuBar(h);
     // FRAMECHANGED | NOACTIVATE | NOZORDER | NOMOVE | NOSIZE.
     return unchecked((int)GetOwner(h,-16).ToInt64()) == desired &&
         SetWindowPos(h,IntPtr.Zero,0,0,0,0,0x0037);
 }
}
'@
[void][GuarderDock]::SetThreadDpiAwarenessContext([IntPtr](-4))
function Read-Record {
    if(Test-Path -LiteralPath $path){Get-Content -LiteralPath $path -Raw | ConvertFrom-Json}
}
function Save-Record($record) {
    # Readers and writers hold the same mutex.
    $record | ConvertTo-Json -Compress | Set-Content -LiteralPath $path -Encoding UTF8
}
function Test-WindowProcess([IntPtr]$handle,[uint32]$processId) {
    [uint32]$actualId=0
    ([GuarderDock]::GetWindowThreadProcessId($handle,[ref]$actualId) -ne 0) -and ($actualId -eq $processId)
}
function Get-Slot([IntPtr]$parent,$geometry) {
    $rect=New-Object GuarderDock+Rect
    $origin=New-Object GuarderDock+Point
    if(-not [GuarderDock]::GetClientRect($parent,[ref]$rect) -or
       -not [GuarderDock]::ClientToScreen($parent,[ref]$origin) -or $rect.R -le $rect.L){
        throw 'Could not read the host client area'
    }
    $scale=($rect.R-$rect.L)/$geometry.Viewport
    @{
        X=$origin.X+[int]($geometry.X*$scale)
        Y=$origin.Y+[int]($geometry.Y*$scale)
        Width=[int]($geometry.Width*$scale)
        Height=[int]($geometry.Height*$scale)
    }
}
function Set-Slot([IntPtr]$child,$slot) {
    # NOACTIVATE | NOZORDER.
    if(-not [GuarderDock]::SetWindowPos($child,[IntPtr]::Zero,$slot.X,$slot.Y,$slot.Width,$slot.Height,0x0014)){
        throw 'Gemini window could not be positioned'
    }
}
function Set-DockedWindow([IntPtr]$child,[IntPtr]$parent,$slot,[bool]$visible) {
    [void][GuarderDock]::SetOwner($child,-8,$parent)
    if([GuarderDock]::GetOwner($child,-8) -ne $parent){throw 'Gemini window ownership could not be set'}
    if([GuarderDock]::IsIconic($child)){[void][GuarderDock]::ShowWindow($child,9)}
    if([GuarderDock]::IsZoomed($child)){
        [void][GuarderDock]::ShowWindow($child,9)
    }
    if(-not [GuarderDock]::ConfigureFrame($child,$true)){throw 'Could not disable Gemini minimize'}
    Set-Slot $child $slot
    if($visible){
        [void][GuarderDock]::ShowWindow($child,4)
        [void][GuarderDock]::SetWindowPos($child,[IntPtr]::Zero,0,0,0,0,0x0013)
    }else{[void][GuarderDock]::ShowWindow($child,0)}
}
function Enter-Lock($mutex,[int]$timeout) {
    try{$mutex.WaitOne($timeout)}
    catch [System.Threading.AbandonedMutexException]{$true}
}
function Hide-Window($record,[IntPtr]$child) {
    if($record.geometry){
        $record.visible=$false
        $record.revision=[guid]::NewGuid().ToString()
        Save-Record $record
    }
    [void][GuarderDock]::ShowWindow($child,0)
}
function Test-ProfileCommand([string]$command) {
    if($command -match '--type='){return $false}
    if($command -match '(?:^|\s)--user-data-dir(?:=|\s+)(?:"([^"]+)"|(\S+))'){
        $value=if($Matches[1]){$Matches[1]}else{$Matches[2]}
        return $value.TrimEnd('\','/').Equals($profile.TrimEnd('\','/'),[StringComparison]::OrdinalIgnoreCase)
    }
    return $false
}
function ChromeProcesses {
    Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { Test-ProfileCommand $_.CommandLine }
}
function Get-PluginWindows {
    # Keep process handles open so PID reuse cannot turn a cached identity into unrelated Chrome.
    if(-not $script:browserScan -or [datetime]::UtcNow -ge $script:browserScan){
        foreach($process in $script:browserProcesses){$process.Dispose()}
        $script:browserProcesses=@(ChromeProcesses | ForEach-Object {
            $process=Get-Process -Id $_.ProcessId -ErrorAction SilentlyContinue
            if($process){try{$null=$process.Handle;$process}catch{$process.Dispose()}}
        })
        $script:browserScan=[datetime]::UtcNow.AddSeconds(2)
    }
    $ids=[uint32[]]@($script:browserProcesses | Where-Object {-not $_.HasExited} | ForEach-Object {$_.Id})
    [GuarderDock]::BrowserWindows($ids)
}
function Hide-PluginWindows {
    foreach($handle in @(Get-PluginWindows)){[void][GuarderDock]::ShowWindow($handle,0)}
}
function Sync-DockWindow($record,$windows) {
    $child=if($record){[IntPtr][long]$record.handle}else{[IntPtr]::Zero}
    $parent=if($record){[IntPtr][long]$record.parent}else{[IntPtr]::Zero}
    $active=$record -and $record.geometry -and $record.visible -and
        $windows -contains $child -and (Test-WindowProcess $child $record.processId) -and
        (Test-WindowProcess $parent $record.parentProcessId) -and
        [GuarderDock]::IsWindowVisible($parent) -and -not [GuarderDock]::IsIconic($parent)
    foreach($handle in $windows){
        if(-not $active -or $handle -ne $child){[void][GuarderDock]::ShowWindow($handle,0)}
    }
    if($active){
        # Dock-only: a drag, maximize or lost owner never grants a desktop window.
        if(-not [GuarderDock]::MovingOrSizing($child)){
            $slot=Get-Slot $parent $record.geometry
            if([GuarderDock]::GetOwner($child,-8) -ne $parent -or
               [GuarderDock]::IsIconic($child) -or [GuarderDock]::IsZoomed($child)){
                Set-DockedWindow $child $parent $slot $true
            }else{
                $rect=New-Object GuarderDock+Rect
                if(-not [GuarderDock]::GetWindowRect($child,[ref]$rect) -or
                   $rect.L -ne $slot.X -or $rect.T -ne $slot.Y -or
                   $rect.R-$rect.L -ne $slot.Width -or $rect.B-$rect.T -ne $slot.Height){Set-Slot $child $slot}
                if(-not [GuarderDock]::IsWindowVisible($child)){[void][GuarderDock]::ShowWindow($child,4)}
            }
        }
    }
}
function Watch-Window($controller,$mutex) {
    [GuarderDock]::ReadCommands()
    $lastError=$null
    $windows=@()
    try{
        # A restarted controller must receive fresh panel geometry before showing anything.
        if(-not (Enter-Lock $mutex 12000)){throw 'Gemini startup cleanup timed out'}
        try{
            $current=Read-Record
            if($current -and $current.geometry){
                $current.visible=$false
                Save-Record $current
            }
            Hide-PluginWindows
        }finally{$mutex.ReleaseMutex()}
        while(-not $controller.HasExited){
            if(Enter-Lock $mutex 0){
                try{
                    $windows=@(Get-PluginWindows)
                    [string]$command=''
                    while([GuarderDock]::Commands.TryDequeue([ref]$command)){
                        if($command -ne 'hide' -and -not $command.StartsWith('show ')){continue}
                        try{
                            $current=Read-Record
                            $child=if($current){[IntPtr][long]$current.handle}else{[IntPtr]::Zero}
                            if($command -eq 'hide'){
                                if($current -and $windows -contains $child){Hide-Window $current $child}
                                Hide-PluginWindows
                                [Console]::WriteLine('hidden')
                                continue
                            }
                            $geometry=$command.Substring(5)|ConvertFrom-Json
                            $parent=if($current){[IntPtr][long]$current.parent}else{[IntPtr]::Zero}
                            if(-not $current.geometry -or $windows -notcontains $child -or
                               -not (Test-WindowProcess $child $current.processId) -or
                               -not (Test-WindowProcess $parent $current.parentProcessId)){
                                [Console]::WriteLine('cold')
                                continue
                            }
                            $current.geometry=$geometry
                            $current.visible=$true
                            $current.revision=[guid]::NewGuid().ToString()
                            Save-Record $current
                            Sync-DockWindow $current $windows
                            [Console]::WriteLine('shown')
                        }catch{
                            [Console]::Error.WriteLine($_.Exception.Message)
                            [Console]::WriteLine('failed')
                        }
                    }
                    Sync-DockWindow (Read-Record) $windows
                    $lastError=$null
                }catch{
                    # Fail closed if state is missing, corrupt or native docking fails.
                    foreach($handle in $windows){[void][GuarderDock]::ShowWindow($handle,0)}
                    if($_.Exception.Message -ne $lastError){
                        $lastError=$_.Exception.Message
                        [Console]::Error.WriteLine($lastError)
                    }
                }finally{$mutex.ReleaseMutex()}
            }
            [void][GuarderDock]::CommandReady.WaitOne(50)
        }
    }finally{
        if(Enter-Lock $mutex 12000){
            try{Hide-PluginWindows}finally{$mutex.ReleaseMutex()}
        }
    }
}
function Find-Chrome {
    foreach($root in @($env:ProgramFiles,${env:ProgramFiles(x86)},$env:LOCALAPPDATA)){
        if($root){
            $candidate=Join-Path $root 'Google/Chrome/Application/chrome.exe'
            if(Test-Path -LiteralPath $candidate -PathType Leaf){return $candidate}
        }
    }
    throw 'Google Chrome was not found'
}
function Invoke-DockAction {
    $browser=@(ChromeProcesses)
    $windows=@([GuarderDock]::BrowserWindows([uint32[]]@($browser | ForEach-Object {$_.ProcessId})))
    $record=try{Read-Record}catch{if($Action -eq 'status'){throw};$null}
    $child=[IntPtr]::Zero
    if($record -and $browser.ProcessId -contains $record.processId){
        $handle=[IntPtr][long]$record.handle
        [uint32]$ownerId=0
        if($windows -contains $handle){
            [void][GuarderDock]::GetWindowThreadProcessId($handle,[ref]$ownerId)
            if($ownerId -eq $record.processId){$child=$handle}
        }
    }
    if($Action -eq 'status'){
        $label=New-Object System.Text.StringBuilder 256
        if($child -ne [IntPtr]::Zero){[void][GuarderDock]::GetWindowText($child,$label,256)}
        @{found=($child -ne [IntPtr]::Zero);visible=[GuarderDock]::IsWindowVisible($child);owned=($record -and (Test-WindowProcess ([IntPtr][long]$record.parent) $record.parentProcessId) -and [GuarderDock]::GetOwner($child,-8) -eq [IntPtr][long]$record.parent);gemini=($label.ToString() -match 'Gemini')}|ConvertTo-Json -Compress
        return
    }
    if($Action -eq 'hide'){
        if($child -ne [IntPtr]::Zero){Hide-Window $record $child}
        Hide-PluginWindows
        return
    }
    $parents=@(Get-Process Antigravity | Where-Object {$_.MainWindowHandle -ne 0 -and $_.Path -eq (Join-Path $env:LOCALAPPDATA 'Programs/antigravity/Antigravity.exe')})
    if($parents.Count -ne 1){throw 'Could not uniquely identify the Antigravity window'}
    if($Viewport -le 0 -or $Width -lt 150 -or $Height -lt 120){throw 'Gemini slot is too small'}
    $parent=$parents[0].MainWindowHandle
    $geometry=@{Viewport=$Viewport;X=$X;Y=$Y;Width=$Width;Height=$Height}
    $slot=Get-Slot $parent $geometry
    # Reuse an unrecorded/hidden app window; MainWindowHandle excludes hidden windows.
    if($child -eq [IntPtr]::Zero -and $windows.Count){
        $child=$windows[0]
        [uint32]$browserId=0
        [void][GuarderDock]::GetWindowThreadProcessId($child,[ref]$browserId)
        $record=@{processId=$browserId}
    }
    foreach($handle in $windows){if($handle -ne $child){[void][GuarderDock]::ShowWindow($handle,0)}}
    if($child -eq [IntPtr]::Zero){
        $chrome=Find-Chrome
        $profileArg='--user-data-dir="'+$profile+'"'
        Start-Process -FilePath $chrome -ArgumentList @($profileArg,'--profile-directory=Default','--no-first-run','--app=https://gemini.google.com/','--window-size=480,640') -WindowStyle Hidden
        $deadline=[DateTime]::UtcNow.AddSeconds(20)
        do {
            Start-Sleep -Milliseconds 250
            $windows=@(Get-PluginWindows)
            if($windows.Count){
                $child=$windows[0]
                [uint32]$browserId=0
                [void][GuarderDock]::GetWindowThreadProcessId($child,[ref]$browserId)
                $record=@{processId=$browserId}
                break
            }
        } until ([DateTime]::UtcNow -ge $deadline)
        if($child -eq [IntPtr]::Zero){throw 'Gemini Chrome window did not appear'}
    }
    Set-DockedWindow $child $parent $slot ([GuarderDock]::IsWindowVisible($parent) -and -not [GuarderDock]::IsIconic($parent))
    Save-Record @{
        handle=$child.ToInt64()
        processId=$record.processId
        parent=$parent.ToInt64()
        parentProcessId=$parents[0].Id
        geometry=$geometry
        visible=$true
        revision=[guid]::NewGuid().ToString()
    }
}

$lock=[Threading.Mutex]::new($false,'Local\GuarderAntigravityGeminiWindow')
try{
    if($Action -eq 'watch'){
        if($ControllerPid -le 0){throw 'Watch requires a controller process ID'}
        $controller=Get-Process -Id $ControllerPid -ErrorAction SilentlyContinue
        if(-not $controller){return}
        $watcher=[Threading.Mutex]::new($false,'Local\GuarderAntigravityGeminiWatcher')
        try{
            if(Enter-Lock $watcher 0){
                try{Watch-Window $controller $lock}
                finally{$watcher.ReleaseMutex()}
            }
        }finally{$watcher.Dispose();$controller.Dispose()}
    }else{
        if(-not (Enter-Lock $lock 12000)){throw 'Gemini window operation timed out'}
        try{Invoke-DockAction}
        finally{$lock.ReleaseMutex()}
    }
}finally{$lock.Dispose()}

