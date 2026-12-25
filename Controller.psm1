# Windows controller identity and bounded LAN on-demand session protocol.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Security
Import-Module (Join-Path $PSScriptRoot 'AndroidControl.psm1') -DisableNameChecking
function New-ControllerId{[guid]::NewGuid().ToString('N')}
function New-ControllerRsa{
 $csp=New-Object Security.Cryptography.CspParameters 24
 $rsa=[Security.Cryptography.RSACryptoServiceProvider]::new(2048,$csp)
 $rsa.PersistKeyInCsp=$false
 $rsa
}
function Get-PendingControllerLease([object[]]$Pending,[string]$Serial,[long]$NowMs=0){
 if(!$NowMs){$NowMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()}
 $match=@($Pending|Where-Object {$_.Serial -eq $Serial -and $_.Session -match '^[0-9a-f]{32}$' -and $NowMs -ge [long]$_.IssuedMs -and ($NowMs-[long]$_.IssuedMs) -lt 160000}|Sort-Object IssuedMs -Descending)
 if($match.Count){return $match[0]}
}
function Get-ControllerPath([string]$DataDir,[string]$Serial){
 if(!$Serial){throw 'Missing device identifier.'}
 $h=[Security.Cryptography.SHA256]::Create()
 try{$name=([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($Serial)))).Replace('-','').ToLowerInvariant()}finally{$h.Dispose()}
 Join-Path (Join-Path $DataDir 'Controllers') ($name+'.dpapi')
}
function Enter-ControllerLock([string]$DataDir,[string]$Serial){
 $path=Get-ControllerPath $DataDir $Serial
 $hash=[Security.Cryptography.SHA256]::Create()
 try{$name=([BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($path.ToLowerInvariant())))).Replace('-','')}finally{$hash.Dispose()}
 $mutex=[Threading.Mutex]::new($false,('Local\AWIC-Record-'+$name))
 try{
  try{$locked=$mutex.WaitOne(5000)}catch [Threading.AbandonedMutexException]{$locked=$true}
  if(!$locked){throw 'Controller record busy.'}
  return $mutex
 }catch{$mutex.Dispose();throw}
}
function Exit-ControllerLock($Mutex){if($Mutex){try{$Mutex.ReleaseMutex()}finally{$Mutex.Dispose()}}}
function Get-ControllerRecord([string]$DataDir,[string]$Serial){
 $path=Get-ControllerPath $DataDir $Serial
 if(!(Test-Path -LiteralPath $path -PathType Leaf)){return}
 $plain=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($path),$null,[Security.Cryptography.DataProtectionScope]::CurrentUser)
 try{
  $record=[Text.Encoding]::UTF8.GetString($plain)|ConvertFrom-Json
  if($record.Serial -ne $Serial -or $record.DeviceId -notmatch '^[0-9a-f]{32}$' -or !$record.KeyXml){throw 'Controller identity is invalid.'}
  $record
 }finally{[Array]::Clear($plain,0,$plain.Length)}
}
function Set-ControllerRecord([string]$DataDir,$Record){
 $path=Get-ControllerPath $DataDir $Record.Serial
 New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path)|Out-Null
 $raw=[Text.Encoding]::UTF8.GetBytes(($Record|ConvertTo-Json -Depth 3 -Compress))
 try{$cipher=[Security.Cryptography.ProtectedData]::Protect($raw,$null,[Security.Cryptography.DataProtectionScope]::CurrentUser)}finally{[Array]::Clear($raw,0,$raw.Length)}
 $tmp=$path+'.'+(New-ControllerId)+'.tmp'
 $backup=$path+'.'+(New-ControllerId)+'.backup';$replaced=$false
 try{
  [IO.File]::WriteAllBytes($tmp,$cipher)
  if(Test-Path -LiteralPath $path){[IO.File]::Replace($tmp,$path,$backup);$replaced=$true}else{[IO.File]::Move($tmp,$path)}
 }finally{
  if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}
  # On failure preserve any recovery copy created by the OS. Both copies are DPAPI encrypted.
  if($replaced -and (Test-Path -LiteralPath $backup)){Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue}
 }
}
function New-ControllerRecord([string]$DataDir,[string]$Serial){
 $lock=Enter-ControllerLock $DataDir $Serial
 try{
 $existing=Get-ControllerRecord $DataDir $Serial
 if($existing){return $existing}
 $rsa=New-ControllerRsa
 try{
  $record=[pscustomobject]@{Serial=$Serial;DeviceId=(New-ControllerId);KeyXml=$rsa.ToXmlString($true);LastIPv4='';Enrolled=$false}
  Set-ControllerRecord $DataDir $record
  $record
 }finally{$rsa.Dispose()}
 }finally{Exit-ControllerLock $lock}
}
function Get-StoredPendingControllerLease([string]$DataDir,[string]$Serial){
 $record=Get-ControllerRecord $DataDir $Serial
 if(!$record -or !$record.Enrolled -or !$record.PendingSession -or !$record.PendingIssuedMs){return}
 Get-PendingControllerLease @([pscustomobject]@{Serial=$Serial;Session=$record.PendingSession;IssuedMs=[long]$record.PendingIssuedMs}) $Serial
}
function Set-StoredPendingControllerLease([string]$DataDir,[string]$Serial,[string]$Session,[long]$IssuedMs){
 $lock=Enter-ControllerLock $DataDir $Serial
 try{
 $record=Get-ControllerRecord $DataDir $Serial
 if(!$record -or !$record.Enrolled -or $Session -notmatch '^[0-9a-f]{32}$'){return}
 $record|Add-Member -NotePropertyName PendingSession -NotePropertyValue $Session -Force
 $record|Add-Member -NotePropertyName PendingIssuedMs -NotePropertyValue $IssuedMs -Force
 Set-ControllerRecord $DataDir $record
 }finally{Exit-ControllerLock $lock}
}
function Clear-StoredPendingControllerLease([string]$DataDir,[string]$Serial,[string]$Session){
 $lock=Enter-ControllerLock $DataDir $Serial
 try{
 $record=Get-ControllerRecord $DataDir $Serial
 if(!$record -or $record.PendingSession -ne $Session){return}
 $record|Add-Member -NotePropertyName PendingSession -NotePropertyValue '' -Force
 $record|Add-Member -NotePropertyName PendingIssuedMs -NotePropertyValue 0 -Force
 Set-ControllerRecord $DataDir $record
 }finally{Exit-ControllerLock $lock}
}
function Get-PrivateLanEndpoint([string]$Address){
 $ip=$null
 if(!$Address -or ![Net.IPAddress]::TryParse($Address,[ref]$ip) -or $ip.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork){return}
 $b=$ip.GetAddressBytes()
 if(!($b[0] -eq 10 -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or ($b[0] -eq 192 -and $b[1] -eq 168))){return}
 if($b[3] -eq 0 -or $b[3] -eq 255){return}
 foreach($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()){
  if($nic.OperationalStatus -ne [Net.NetworkInformation.OperationalStatus]::Up -or $nic.NetworkInterfaceType -in @([Net.NetworkInformation.NetworkInterfaceType]::Loopback,[Net.NetworkInformation.NetworkInterfaceType]::Tunnel)){continue}
  foreach($u in $nic.GetIPProperties().UnicastAddresses){
   if($u.Address.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or !$u.IPv4Mask){continue}
   $local=$u.Address.GetAddressBytes();$mask=$u.IPv4Mask.GetAddressBytes()
   $same=$true;$hostZero=$true;$hostOne=$true
   for($i=0;$i -lt 4;$i++){if(($b[$i] -band $mask[$i]) -ne ($local[$i] -band $mask[$i])){$same=$false};$hostBits=$b[$i] -band (255 -bxor $mask[$i]);if($hostBits -ne 0){$hostZero=$false};if($hostBits -ne (255 -bxor $mask[$i])){$hostOne=$false}}
   if($same -and !$hostZero -and !$hostOne -and !$ip.Equals($u.Address)){return $ip}
  }
 }
}
function Get-DirectedPrivateBroadcast([Net.IPAddress]$Local,[Net.IPAddress]$Mask){
 if(!$Local -or !$Mask -or $Local.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or $Mask.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork){return}
 $b=$Local.GetAddressBytes();$m=$Mask.GetAddressBytes()
 if(!($b[0] -eq 10 -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or ($b[0] -eq 192 -and $b[1] -eq 168))){return}
 $bits=($m|ForEach-Object {[Convert]::ToString($_,2).PadLeft(8,'0')}) -join ''
 # Bound to conventional private LAN sizes; never broadcast to a public or /8 network.
 if($bits -notmatch '^1{16,30}0+$'){return}
 $bytes=New-Object byte[] 4
 for($i=0;$i -lt 4;$i++){$bytes[$i]=[byte]($b[$i] -bor (255 -bxor $m[$i]))}
 $result=[Net.IPAddress]::new($bytes)
 if(!$result.Equals($Local)){return $result}
}
function Get-ControllerBroadcastTargets{
 $used=@{}
 foreach($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()){
  if($nic.OperationalStatus -ne [Net.NetworkInformation.OperationalStatus]::Up -or $nic.NetworkInterfaceType -notin @([Net.NetworkInformation.NetworkInterfaceType]::Ethernet,[Net.NetworkInformation.NetworkInterfaceType]::Wireless80211)){continue}
  foreach($u in $nic.GetIPProperties().UnicastAddresses){
   if($u.Address.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or !$u.IPv4Mask){continue}
   $dest=Get-DirectedPrivateBroadcast $u.Address $u.IPv4Mask
   if(!$dest -or $used.ContainsKey($dest.ToString())){continue}
   $used[$dest.ToString()]=$true
   [pscustomobject]@{Local=$u.Address;Destination=$dest}
   if($used.Count -ge 2){return}
  }
 }
}
function Get-VerifiedTlsIPv4($Device,[object[]]$Services){
 if(!$Device -or $Device.State -ne 'device' -or $Device.Kind -ne 'TLS' -or !$Device.Serial){return}
 $targets=@($Services|Where-Object {$_.Type -eq '_adb-tls-connect._tcp' -and $_.Address -notmatch ':5555$' -and ((($_.Name+'._adb-tls-connect._tcp') -eq $Device.Transport) -or $_.Address -eq $Device.Transport) -and $_.Name -match ('^adb-'+[regex]::Escape($Device.Serial)+'(?:-|$|\s)')}|Select-Object -ExpandProperty Address -Unique)
 if($targets.Count -ne 1 -or $targets[0] -notmatch '^(\d{1,3}(?:\.\d{1,3}){3}):\d+$'){return}
 $ip=Get-PrivateLanEndpoint $Matches[1]
 if($ip){$ip.ToString()}
}
function New-ControllerPacket($Record,[string]$Session,[ValidateSet('WAKE','RENEW','END')][string]$Action,[long]$IssuedMs=0,[string]$Nonce=''){
 if(!$Record.Enrolled -or $Record.DeviceId -notmatch '^[0-9a-f]{32}$' -or $Session -notmatch '^[0-9a-f]{32}$'){throw 'Controller is not enrolled.'}
 if(!$IssuedMs){$IssuedMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()}
 if(!$Nonce){$Nonce=New-ControllerId}
 if($Nonce -notmatch '^[0-9a-f]{32}$'){throw 'Invalid nonce.'}
 $prefix="AWIC1|$($Record.DeviceId)|$Session|$Action|$IssuedMs|$Nonce"
 $rsa=New-ControllerRsa
 try{
  $rsa.FromXmlString([string]$Record.KeyXml)
  $sig=$rsa.SignData([Text.Encoding]::ASCII.GetBytes($prefix),[Security.Cryptography.CryptoConfig]::MapNameToOID('SHA256'))
  $prefix+'|'+[Convert]::ToBase64String($sig)
 }finally{$rsa.Dispose()}
}
function Send-ControllerDatagram($Record,[string]$Session,[string]$Action,[Net.IPAddress]$Destination,[Net.IPAddress]$Local,[switch]$Broadcast){
 $packet=New-ControllerPacket $Record $Session $Action
 $udp=if($Local){[Net.Sockets.UdpClient]::new([Net.IPEndPoint]::new($Local,0))}else{[Net.Sockets.UdpClient]::new()}
 try{
  $udp.EnableBroadcast=[bool]$Broadcast
  $bytes=[Text.Encoding]::ASCII.GetBytes($packet)
  $null=$udp.Send($bytes,$bytes.Length,[Net.IPEndPoint]::new($Destination,41753));return $true
 }finally{$udp.Close()}
}
function Send-ControllerAction([string]$DataDir,[string]$Serial,[string]$Session,[ValidateSet('WAKE','RENEW','END')][string]$Action){
 $record=Get-ControllerRecord $DataDir $Serial
 if(!$record -or !$record.Enrolled){return $false}
 $ip=Get-PrivateLanEndpoint $record.LastIPv4;$sent=$false
 if($ip){try{if(Send-ControllerDatagram $record $Session $Action $ip $null){$sent=$true}}catch{}}
 # UDP has no response, and the previous IP may have been reassigned. A single signed
 # directed broadcast on at most two private local interfaces is a bounded WAKE fallback,
 # not a subnet scan. Renew/end are always unicast to the verified device endpoint.
 if($Action -eq 'WAKE'){
  foreach($target in @(Get-ControllerBroadcastTargets)){
   try{if(Send-ControllerDatagram $record $Session $Action $target.Destination $target.Local -Broadcast){$sent=$true}}catch{}
  }
 }
 return $sent
}
function Update-ControllerEndpoint([string]$DataDir,$Device,[object[]]$Services){
 $lock=Enter-ControllerLock $DataDir $Device.Serial
 try{
 $record=Get-ControllerRecord $DataDir $Device.Serial
 if(!$record -or !$record.Enrolled){return}
 $ip=Get-VerifiedTlsIPv4 $Device $Services
 if($ip -and $record.LastIPv4 -ne $ip){$record.LastIPv4=$ip;Set-ControllerRecord $DataDir $record}
 }finally{Exit-ControllerLock $lock}
}
function Register-Controller([string]$DataDir,[string]$Adb,[string]$Transport,[string]$Serial,[switch]$UserConfirmed){
 if(!$UserConfirmed){throw '请先确认在可信 Wi-Fi 下启用按需连接。'}
 $device=Get-VerifiedAndroidTransport $Adb $Transport $Serial
 if($device.Kind -ne 'TLS'){throw '按需连接仅支持已配对的无线调试安全连接。'}
 $ip=Get-VerifiedTlsIPv4 $device @(Get-TlsServices $Adb)
 if(!$ip){throw '未确认设备可信局域网地址。请保持设备联网后重试。'}
 $record=New-ControllerRecord $DataDir $Serial
 $rsa=New-ControllerRsa
 try{$rsa.FromXmlString([string]$record.KeyXml);$pub=$rsa.ExportParameters($false)}finally{$rsa.Dispose()}
 $response=Invoke-Adb $Adb @('-s',$Transport,'shell','am','broadcast','-n','com.rizetngan.androidwificontrol.companion/.ControllerReceiver','-a','com.rizetngan.androidwificontrol.companion.ENROLL_CONTROLLER','--es','device_id',$record.DeviceId,'--es','modulus',[Convert]::ToBase64String($pub.Modulus),'--es','exponent',[Convert]::ToBase64String($pub.Exponent)) 12000
 # Android emits this explicit successful result only after local consent and trusted Wi-Fi validation.
 if($response -notmatch '(?im)Broadcast completed: result=1,\s*data="AWIC_ENROLLED"(?:,|\s|$)'){throw '设备未确认注册。请保持设备亮屏、设备助手在前台，确认已启用按需连接并连接可信 Wi-Fi 后重试；不会自动开启。'}
 $lock=Enter-ControllerLock $DataDir $Serial
 try{
  $latest=Get-ControllerRecord $DataDir $Serial
  if(!$latest -or $latest.DeviceId -ne $record.DeviceId){throw '注册期间电脑身份已变化，请重新确认。'}
  $latest.Enrolled=$true;$latest.LastIPv4=$ip
  Set-ControllerRecord $DataDir $latest
 }finally{Exit-ControllerLock $lock}
 $true
}
Export-ModuleMember -Function *
