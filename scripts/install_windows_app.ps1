<#
Simple installer to register a built Windows release in Start Menu and Desktop.
Usage:
  powershell -ExecutionPolicy Bypass -File scripts/install_windows_app.ps1 -ExePath "C:\path\to\Disciplo.exe" -IconPath "C:\path\to\icon.ico"
If ExePath is a folder containing the built release, pass the exe path explicitly.
#>
param(
    [Parameter(Mandatory=$true)] [string]$ExePath,
    [string]$IconPath = $null,
    [string]$AppName = "Disciplo",
    [switch]$CreateDesktopShortcut
)

if (!(Test-Path $ExePath)) {
    Write-Error "Exe not found: $ExePath"
    exit 1
}

$installDir = Join-Path -Path $env:LOCALAPPDATA -ChildPath $AppName
New-Item -ItemType Directory -Path $installDir -Force | Out-Null

$exeFileName = Split-Path -Path $ExePath -Leaf
Copy-Item -Path $ExePath -Destination (Join-Path $installDir $exeFileName) -Force

# Create Start Menu shortcut for current user
$wsh = New-Object -ComObject WScript.Shell
$startMenuFolder = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
$shortcutPath = Join-Path $startMenuFolder "$AppName.lnk"
$sc = $wsh.CreateShortcut($shortcutPath)
$sc.TargetPath = Join-Path $installDir $exeFileName
$sc.WorkingDirectory = $installDir
if ($IconPath -and (Test-Path $IconPath)) { $sc.IconLocation = $IconPath }
$sc.Save()
Write-Output "Start Menu shortcut created: $shortcutPath"

if ($CreateDesktopShortcut) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    $desktopShortcut = Join-Path $desktop "$AppName.lnk"
    $sc2 = $wsh.CreateShortcut($desktopShortcut)
    $sc2.TargetPath = Join-Path $installDir $exeFileName
    $sc2.WorkingDirectory = $installDir
    if ($IconPath -and (Test-Path $IconPath)) { $sc2.IconLocation = $IconPath }
    $sc2.Save()
    Write-Output "Desktop shortcut created: $desktopShortcut"
}

Write-Output "Installed $AppName to $installDir"

# Optional: register file associations or add to registry here if desired

exit 0
