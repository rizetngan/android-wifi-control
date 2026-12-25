param([Parameter(Mandatory=$true)][string]$Archive,[Parameter(Mandatory=$true)][string]$Exe,[Parameter(Mandatory=$true)][string]$Sha256)
$ErrorActionPreference='Stop'
function Assert($condition,$message){if(!$condition){throw $message}}
$temp=Join-Path $env:TEMP ('AWIC-Bridge-QA-'+[Guid]::NewGuid().ToString('N'))
try{
 Expand-Archive -LiteralPath $Archive -DestinationPath $temp
 $required=@('Android-WiFi-Control.ps1','AndroidControl.psm1','Install-AndroidShortcut.ps1','Start-AndroidControl.bat','README.md','Scrcpy-Session.ps1')
 foreach($name in $required){Assert (Test-Path -LiteralPath (Join-Path $temp $name) -PathType Leaf) ('Missing old updater dependency: '+$name)}
 $script=Join-Path $temp 'Android-WiFi-Control.ps1'
 $errors=$null;$tokens=$null
 $null=[System.Management.Automation.Language.Parser]::ParseFile($script,[ref]$tokens,[ref]$errors)
 Assert ($errors.Count -eq 0) 'Bridge parser failed'
 $file='Android-WiFi-Control-v3.0.0-Windows.exe'
 $sums=Join-Path $temp 'SHA256SUMS.txt'
 "$Sha256  $file"|Set-Content -LiteralPath $sums -Encoding ASCII
 & $script -VerifyOnly -TestExe $Exe -TestSums $sums
 # No execution in VerifyOnly. Reject both corrupted hash and corrupted executable.
 ('0'*64+'  '+$file)|Set-Content -LiteralPath $sums -Encoding ASCII
 $rejected=$false;try{& $script -VerifyOnly -TestExe $Exe -TestSums $sums}catch{$rejected=$true}
 Assert $rejected 'Altered checksum was accepted'
 "$Sha256  $file"|Set-Content -LiteralPath $sums -Encoding ASCII
 $bad=Join-Path $temp 'tampered.exe'
 Copy-Item -LiteralPath $Exe -Destination $bad
 $f=[IO.File]::Open($bad,[IO.FileMode]::Append);try{$f.WriteByte(0)}finally{$f.Dispose()}
 $rejected=$false;try{& $script -VerifyOnly -TestExe $bad -TestSums $sums}catch{$rejected=$true}
 Assert $rejected 'Altered executable was accepted'
 Write-Output 'Legacy bridge requirements/parser/valid-and-invalid-checksum tests PASS'
}finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Recurse -Force}}
