# Build an unsigned per-user setup with the app-local MSVC redistributable.
param(
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$Destination
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Assert-RuntimeSignature([string]$Path) {
    $signature = Get-AuthenticodeSignature -LiteralPath $Path
    if ($signature.Status -ne 'Valid') { throw "Invalid runtime signature on $Path." }
    $cert = $signature.SignerCertificate
    if ($cert.Subject -match '(^|, )CN=Microsoft Corporation(,|$)') { return }

    # Visual Studio 18 delivers VC145 through the Windows compatibility publisher.
    # Require its specific issuing CA and Microsoft product metadata in the signed DLL.
    $compat = '(^|, )CN=Microsoft Windows Software Compatibility Publisher(,|$)'
    $issuer = '(^|, )CN=Microsoft Windows Third Party Component CA 2013(,|$)'
    $info = (Get-Item -LiteralPath $Path).VersionInfo
    if ($cert.Subject -notmatch $compat -or $cert.Issuer -notmatch $issuer -or
        $info.CompanyName -ne 'Microsoft Corporation' -or
        $info.OriginalFilename -ne [IO.Path]::GetFileName($Path)) {
        throw "Unexpected runtime publisher or file identity on $Path ($($info.CompanyName), $($info.OriginalFilename))."
    }
}

function Copy-AppRuntime([string]$Folder) {
    $locator = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $locator -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or !$vs) { throw 'MSVC installation not found.' }
    $redist = Get-ChildItem "$vs\VC\Redist\MSVC" -Directory |
        Where-Object Name -Match '^\d+\.\d+\.\d+$' |
        Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    $crt = Get-Item "$($redist.FullName)\x64\Microsoft.VC*.CRT" | Select-Object -First 1
    $libraries = @('msvcp140', 'msvcp140_1', 'msvcp140_2', 'vcruntime140', 'vcruntime140_1', 'concrt140')
    foreach ($extra in 'msvcp140_atomic_wait', 'msvcp140_codecvt_ids', 'vcruntime140_threads') {
        if (Test-Path -LiteralPath (Join-Path $crt.FullName "$extra.dll")) { $libraries += $extra }
    }
    foreach ($dll in $libraries) {
        $path = Join-Path $crt.FullName "$dll.dll"
        Assert-RuntimeSignature $path
        Copy-Item -LiteralPath $path -Destination $Folder
    }
}

function Write-UninstallList([string]$Folder, [string]$Manifest) {
    # Never recursively remove a user-writable installation directory.
    $entries = Get-ChildItem -LiteralPath $Folder -Force -Recurse |
        Sort-Object -Property FullName -Descending
    $commands = foreach ($entry in $entries) {
        $name = [IO.Path]::GetRelativePath($Folder, $entry.FullName)
        if ($entry.LinkType -or $name -match '[\r\n"\$]' -or $name.StartsWith('..')) {
            throw 'Unsupported release bundle entry.'
        }
        $command = if ($entry.PSIsContainer) { 'RMDir' } else { 'Delete' }
        '{0} "$INSTDIR\{1}"' -f $command, $name
    }
    Set-Content -LiteralPath $Manifest -Value $commands -Encoding utf8BOM
}

function Install-BuildCompiler([string]$Directory) {
    $url = 'https://downloads.sourceforge.net/project/nsis/NSIS%203/3.13/nsis-3.13-setup.exe'
    $uri = 'https://sourceforge.net/projects/nsis/files/NSIS%203/3.13/nsis-3.13-setup.exe/download'
    $hash = 'DB9A1038BBC0E53FEF24F423FD609979BD578E942F1BE1198DB186D1C42652A3'
    $file = Join-Path $Directory 'compiler.exe'
    foreach ($source in $url, $uri) {
        & curl.exe --proto '=https' --proto-redir '=https' --fail --silent --show-error --location `
            --max-time 90 --output $file $source
        if ($LASTEXITCODE -eq 0 -and (Get-FileHash $file -Algorithm SHA256).Hash -eq $hash) {
            & 7z.exe x -y -bso0 "-o$Directory" $file
            if ($LASTEXITCODE -ne 0) { throw 'Could not extract NSIS.' }
            return
        }
    }
    throw 'Unable to verify NSIS 3.13.'
}

$gitBash = Join-Path $env:ProgramFiles 'Git\bin\bash.exe'
if (!(Test-Path -LiteralPath $gitBash)) { $gitBash = 'bash' }
& $gitBash tool/package/validate_version.sh $Version
if ($LASTEXITCODE -ne 0) { throw 'Invalid version.' }
$bundle = (Resolve-Path 'build/windows/x64/runner/Release').Path
foreach ($file in 'transcriber.exe', 'flutter_windows.dll', 'data/app.so',
                  'data/flutter_assets/AssetManifest.bin', 'data/flutter_assets/NOTICES.Z', 'sqlite3.dll') {
    if ((Get-Item (Join-Path $bundle $file)).Length -le 0) { throw "Missing $file." }
}
Copy-AppRuntime $bundle
foreach ($font in 'Geist-Regular.ttf', 'Geist-Medium.ttf', 'Geist-SemiBold.ttf', 'Geist-Bold.ttf', 'LICENSE.txt') {
    $asset = "assets/fonts/geist/$font"
    $installed = Join-Path $bundle "data/flutter_assets/$asset"
    if ((Get-FileHash $asset).Hash -ne (Get-FileHash $installed).Hash) {
        throw 'Invalid desktop font bundle.'
    }
}
Copy-Item LICENSE -Destination (Join-Path $bundle 'LICENSE.txt')
$target = [IO.Directory]::CreateDirectory($Destination).FullName
$outputFile = Join-Path $target "transcriber-$Version-windows-x64.exe"
$icon = (Resolve-Path 'windows/runner/resources/app_icon.ico').Path
$temp = [IO.Directory]::CreateTempSubdirectory('transcriber-nsis-')
try {
    Install-BuildCompiler $temp.FullName
    $manifest = Join-Path $temp.FullName 'uninstall.nsh'
    Write-UninstallList $bundle $manifest
    & "$($temp.FullName)\makensis.exe" /V2 /WX /INPUTCHARSET UTF8 `
        "/DAPP_VERSION=$Version" "/DICON_FILE=$icon" "/DBUNDLE=$bundle" `
        "/DUNINSTALL_FILES=$manifest" "/DOUTPUT_FILE=$outputFile" "$PSScriptRoot\installer.nsi"
    if ($LASTEXITCODE -ne 0 -or (Get-Item $outputFile).Length -lt 1MB) {
        throw 'Installer build failed.'
    }
} finally {
    $temp.Delete($true)
}
