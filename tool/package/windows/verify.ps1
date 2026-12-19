# Run only on a fresh, disposable GitHub runner. Never replace a local install.
param([Parameter(Mandatory)][string]$Installer)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -Name Window -Namespace TranscriberTest -MemberDefinition @'
    [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    public static extern System.IntPtr GetProp(System.IntPtr window, string name);
'@
$root = Join-Path $env:LOCALAPPDATA 'Programs\Transcriber'
$key = 'HKCU:\Software\Classes\Transcriber.Audio\shell\open\command'
$link = Join-Path ([Environment]::GetFolderPath('SendTo')) 'Transcriber.lnk'
$start = Join-Path ([Environment]::GetFolderPath('Programs')) 'Transcriber.lnk'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or (Test-Path $root) -or
    (Test-Path $key) -or (Test-Path $link) -or (Test-Path $start)) {
    throw 'Installer verification needs a clean hosted runner.'
}

function Invoke-Setup([string]$Path) {
    $process = Start-Process -FilePath $Path -ArgumentList '/S' -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Setup failed with exit code $($process.ExitCode)." }
}

function Test-InstalledFiles([string]$Source, [string]$Installed) {
    foreach ($file in Get-ChildItem -LiteralPath $Source -File -Recurse -Force) {
        $relative = [IO.Path]::GetRelativePath($Source, $file.FullName)
        $copy = Join-Path $Installed $relative
        if (!(Test-Path -LiteralPath $copy -PathType Leaf) -or
            (Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath $copy).Hash) {
            throw "Installer did not preserve $relative."
        }
    }
}

$bundle = (Resolve-Path 'build/windows/x64/runner/Release').Path
Invoke-Setup (Resolve-Path $Installer).Path
Test-InstalledFiles $bundle $root
$exe = Join-Path $root 'transcriber.exe'
if (!(Test-Path $link) -or !(Test-Path $start) -or
    (Get-Item $key).GetValue('') -ne ('"{0}" "%1"' -f $exe)) {
    throw 'Missing Explorer integrations.'
}
function Assert-InstalledAppLifecycle([string]$Path) {
    $instance = Start-Process -FilePath $Path -PassThru
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $ready = $false
    while (!$instance.HasExited -and !$ready -and $timer.Elapsed.TotalSeconds -lt 60) {
        Start-Sleep -Milliseconds 250
        $instance.Refresh()
        $window = $instance.MainWindowHandle
        $ready = $window -ne [IntPtr]::Zero -and
            [TranscriberTest.Window]::GetProp($window, 'Transcriber.Ready') -eq $window
    }
    if ($instance.HasExited -or !$ready -or !$instance.Responding) {
        throw 'Installed app failed to initialize its storage and desktop host.'
    }
    $second = Start-Process -FilePath $Path -PassThru
    if (!$second.WaitForExit(15000) -or $second.ExitCode -ne 0 -or $instance.HasExited) {
        throw 'The second launch did not return to the running app.'
    }
    if (!$instance.CloseMainWindow() -or !$instance.WaitForExit(15000) -or $instance.ExitCode -ne 0) {
        throw 'Installed app did not exit normally.'
    }
}

Assert-InstalledAppLifecycle $exe

$otherFile = Join-Path $root 'unrelated.txt'
Set-Content -LiteralPath $otherFile -Value 'must survive uninstall'
Invoke-Setup (Join-Path $root 'Uninstall.exe')
if ((Test-Path $exe) -or (Test-Path $key) -or (Test-Path $link) -or
    (Test-Path $start) -or !(Test-Path $otherFile)) {
    throw 'Unexpected uninstall result.'
}
