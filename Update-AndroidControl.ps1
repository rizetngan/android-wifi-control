param(
 [switch]$DownloadOnly,
 [switch]$SuiteLauncher,
 [string]$InstallDir=(Join-Path $env:LOCALAPPDATA 'Programs\AndroidWiFiControl'),
 [switch]$NoLaunch,
 [string]$Version,
 [int]$WaitForPid
)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$headers=@{'User-Agent'='AndroidWiFiControlInstaller';'Accept'='application/vnd.github+json'}
if($Version -and $Version -notmatch '^\d+\.\d+\.\d+$'){throw 'Invalid version.'}
$releaseUrl=if($Version){'https://api.github.com/repos/rizetngan/android-wifi-control/releases/tags/v'+$Version}else{'https://api.github.com/repos/rizetngan/android-wifi-control/releases/latest'}
$release=Invoke-RestMethod -Uri $releaseUrl -Headers $headers -TimeoutSec 30
if($release.draft -or $release.prerelease -or $release.tag_name -notmatch '^v\d+\.\d+\.\d+$'){throw 'No stable release found.'}
$name=if($SuiteLauncher){'Android-WiFi-Control-'+$release.tag_name+'-Windows.exe'}else{'Android-WiFi-Control-'+$release.tag_name+'-Windows.zip'}
$asset=@($release.assets|Where-Object name -eq $name)
$sums=@($release.assets|Where-Object name -eq 'SHA256SUMS.txt')
if($asset.Count -ne 1 -or $sums.Count -ne 1){throw 'Release package or SHA256SUMS.txt missing.'}
$downloadRoot='https://github.com/rizetngan/android-wifi-control/releases/download/'+$release.tag_name+'/'
if($asset[0].browser_download_url -ne ($downloadRoot+$name) -or $sums[0].browser_download_url -ne ($downloadRoot+'SHA256SUMS.txt')){throw 'Unexpected release download URL.'}
$temp=Join-Path $env:TEMP ('android-wifi-control-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp|Out-Null
$zip=Join-Path $temp $name
$checksum=Join-Path $temp 'SHA256SUMS.txt'
try{
 Invoke-WebRequest -UseBasicParsing -Uri $asset[0].browser_download_url -OutFile $zip
 Invoke-WebRequest -UseBasicParsing -Uri $sums[0].browser_download_url -OutFile $checksum
 $pattern='^([a-fA-F0-9]{64})\s+\*?'+[regex]::Escape($name)+'$'
 $expected=@(Get-Content -LiteralPath $checksum | ForEach-Object {if($_ -match $pattern){$Matches[1].ToLowerInvariant()}})
 if($expected.Count -ne 1 -or (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected[0]){throw 'SHA-256 verification failed.'}
 Write-Host ('Verified '+$release.tag_name+' SHA-256 '+$expected[0])
 if($DownloadOnly){Write-Host ('Downloaded: '+$zip);return}
 if($SuiteLauncher){
  if([version]$release.tag_name.TrimStart('v') -le [version]'3.0.0'){throw 'Refusing a downgrade or same-version install.'}
  if($WaitForPid){Wait-Process -Id $WaitForPid -Timeout 45 -ErrorAction SilentlyContinue;if(Get-Process -Id $WaitForPid -ErrorAction SilentlyContinue){throw 'Application did not exit.'}}
  # Keep the verified new launcher in a unique local cache. It installs to a new versioned folder and preserves settings.
  $cache=Join-Path $env:LOCALAPPDATA ('AndroidWiFiControlSuite/Updates/'+$release.tag_name+'-'+$expected[0].Substring(0,12))
  New-Item -Path $cache -ItemType Directory -Force|Out-Null
  $exe=Join-Path $cache $name
  if(Test-Path -LiteralPath $exe){if((Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected[0]){throw 'Cached update hash mismatch. No files overwritten.'}}
  else{[IO.File]::Copy($zip,$exe,$false)}
  if(!$NoLaunch){Start-Process -FilePath $exe}
  return
 }
 $stage=Join-Path $temp 'stage'
 Expand-Archive -LiteralPath $zip -DestinationPath $stage
 $files=@('Android-WiFi-Control.ps1','AndroidControl.psm1','Install-AndroidShortcut.ps1','Start-AndroidControl.bat','README.md')
 if([version]$release.tag_name.TrimStart('v') -ge [version]'2.1.0'){$files+= 'Scrcpy-Session.ps1'}
 if([version]$release.tag_name.TrimStart('v') -ge [version]'2.2.1'){$files+= 'scrcpy-server-ime-5.0.1.jar';$files+='SCRCPY-LICENSE.txt';$files+='SCRCPY-IME.patch';$files+='SCRCPY-IME-BUILD.md'}
 foreach($file in $files){if(!(Test-Path -LiteralPath (Join-Path $stage $file) -PathType Leaf)){throw ('Missing package file: '+$file)}}
 if($WaitForPid){Wait-Process -Id $WaitForPid -Timeout 45 -ErrorAction SilentlyContinue;if(Get-Process -Id $WaitForPid -ErrorAction SilentlyContinue){throw 'Application did not exit.'}}
 if(Test-Path -LiteralPath (Join-Path $stage 'Update-AndroidControl.ps1')){$files+='Update-AndroidControl.ps1'}
 $running=@(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object {$_.ProcessId -ne $PID -and $_.CommandLine -match 'Android-WiFi-Control\.ps1'})
 if($running.Count){throw 'Close Android WiFi Control before installing or updating. No running application was stopped.'}
 New-Item -ItemType Directory -Force -Path $InstallDir|Out-Null
 $backup=Join-Path $temp 'backup';New-Item -ItemType Directory -Path $backup|Out-Null
 $existing=@()
 foreach($file in $files){if(Test-Path -LiteralPath (Join-Path $InstallDir $file)){$existing+=$file;Copy-Item -LiteralPath (Join-Path $InstallDir $file) -Destination $backup}}
 try{foreach($file in $files){Copy-Item -LiteralPath (Join-Path $stage $file) -Destination (Join-Path $InstallDir $file) -Force}}
 catch{foreach($file in $files){if($file -in $existing){Copy-Item -LiteralPath (Join-Path $backup $file) -Destination (Join-Path $InstallDir $file) -Force}else{Remove-Item -LiteralPath (Join-Path $InstallDir $file) -ErrorAction SilentlyContinue}};throw}
 if(Test-Path -LiteralPath (Join-Path $stage 'README.en.md')){Copy-Item -LiteralPath (Join-Path $stage 'README.en.md') -Destination $InstallDir -Force}
 if(Test-Path -LiteralPath (Join-Path $stage 'docs\media')){New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir 'docs')|Out-Null; Copy-Item -LiteralPath (Join-Path $stage 'docs\media') -Destination (Join-Path $InstallDir 'docs') -Recurse -Force}
 & (Join-Path $InstallDir 'Install-AndroidShortcut.ps1')
 Write-Host ('Installed: '+$InstallDir)
 Write-Host 'Existing android.local.json was preserved. Select your official scrcpy folder in the app on first use.'
 if(!$NoLaunch){Start-Process -FilePath (Join-Path $InstallDir 'Start-AndroidControl.bat') -WorkingDirectory $InstallDir}
}finally{
 if(!$DownloadOnly){Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue}
}
