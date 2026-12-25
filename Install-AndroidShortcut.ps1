param([string]$LauncherPath)
$ErrorActionPreference='Stop'
$desktop=[Environment]::GetFolderPath('DesktopDirectory')
$w=New-Object -ComObject WScript.Shell
$name=if($LauncherPath){'Android WiFi Control Suite.lnk'}else{'Android WiFi Control.lnk'}
$s=$w.CreateShortcut((Join-Path $desktop $name))
$s.TargetPath=if($LauncherPath){$LauncherPath}else{Join-Path $PSScriptRoot 'Start-AndroidControl.bat'}
$s.WorkingDirectory=$PSScriptRoot
$s.Description='Android WiFi Control'
$s.Save()
