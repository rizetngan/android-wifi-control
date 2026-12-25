$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot '..\Controller.psm1') -Force
function Assert($condition,$message){if(!$condition){throw $message}}
$qa=Join-Path $env:TEMP ('AWIC-Controller-QA-'+[guid]::NewGuid().ToString('N'))
try{
 $a=New-ControllerRecord $qa 'QA-device-A'
 $b=New-ControllerRecord $qa 'QA-device-B'
 Assert ($a.DeviceId -ne $b.DeviceId -and $a.KeyXml -ne $b.KeyXml) 'Different per-device identities'
 Assert (!($a.Enrolled)) 'Never assumes enrollment'
 $a.Enrolled=$true
 Set-ControllerRecord $qa $a
 $loaded=Get-ControllerRecord $qa 'QA-device-A'
 Assert ($loaded.DeviceId -eq $a.DeviceId -and $loaded.KeyXml -eq $a.KeyXml -and $loaded.Enrolled) 'DPAPI CurrentUser record round trip'
 Assert (@(Get-ChildItem -LiteralPath (Join-Path $qa 'Controllers') -Force|Where-Object Name -match '\.(tmp|backup)$').Count -eq 0) 'Successful atomic replace has no owned temporary backup remaining'
 $raw=[IO.File]::ReadAllBytes((Get-ControllerPath $qa 'QA-device-A'))
 Assert ([Text.Encoding]::UTF8.GetString($raw) -notmatch 'RSAKeyValue|<D>') 'No plaintext key in file'
 $session=New-ControllerId
 $pending=@([pscustomobject]@{Serial='QA-device-A';Session=$session;IssuedMs=100000},[pscustomobject]@{Serial='QA-device-B';Session=(New-ControllerId);IssuedMs=100001})
 Assert ((Get-PendingControllerLease $pending 'QA-device-A' 120000).Session -eq $session) 'Startup wake and active control share exact lease'
 Assert (!(Get-PendingControllerLease $pending 'QA-device-A' 260000)) 'Expired pending lease is discarded'
 Assert (!(Get-PendingControllerLease $pending 'QA-device-C' 120000)) 'No cross-device handoff'
 Set-StoredPendingControllerLease $qa 'QA-device-A' $session ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
 Assert ((Get-StoredPendingControllerLease $qa 'QA-device-A').Session -eq $session) 'Persisted DPAPI lease survives app reopen'
 Clear-StoredPendingControllerLease $qa 'QA-device-A' (New-ControllerId)
 Assert ((Get-StoredPendingControllerLease $qa 'QA-device-A').Session -eq $session) 'Unrelated lease cannot clear pending'
 Clear-StoredPendingControllerLease $qa 'QA-device-A' $session
 Assert (!(Get-StoredPendingControllerLease $qa 'QA-device-A')) 'Matching session clears pending'
 $packet=New-ControllerPacket $loaded $session 'WAKE'
 $parts=$packet.Split('|')
 Assert ($parts.Count -eq 7 -and $parts[0] -eq 'AWIC1' -and $parts[1] -eq $a.DeviceId -and $parts[2] -eq $session -and $parts[3] -eq 'WAKE' -and $parts[5] -match '^[0-9a-f]{32}$') 'Packet grammar'
 Assert ([Math]::Abs([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()-[long]$parts[4]) -lt 3000) 'Fresh timestamp'
 $pub=New-ControllerRsa
 try{
  $pub.FromXmlString($a.KeyXml)
  $publicXml=$pub.ToXmlString($false)
 }finally{$pub.Dispose()}
 $verify=New-ControllerRsa
 try{
  $verify.FromXmlString($publicXml)
  $unsigned=[Text.Encoding]::ASCII.GetBytes(($parts[0..5] -join '|'))
  Assert ($verify.VerifyData($unsigned,[Security.Cryptography.CryptoConfig]::MapNameToOID('SHA256'),[Convert]::FromBase64String($parts[6]))) 'RSA SHA256 PKCS1v1.5 signature valid'
  $tampered=[Text.Encoding]::ASCII.GetBytes(($parts[0..5] -join '|').Replace('WAKE','END'))
  Assert (!$verify.VerifyData($tampered,[Security.Cryptography.CryptoConfig]::MapNameToOID('SHA256'),[Convert]::FromBase64String($parts[6]))) 'Tampered action invalid'
 }finally{$verify.Dispose()}
 $renew=(New-ControllerPacket $loaded $session 'RENEW').Split('|')
 $end=(New-ControllerPacket $loaded $session 'END').Split('|')
 Assert ($renew[5] -ne $parts[5] -and $end[5] -ne $renew[5]) 'Nonce not reused'
 Assert (!(Get-PrivateLanEndpoint '8.8.8.8')) 'Do not send to Internet address'
 Assert (!(Get-PrivateLanEndpoint '127.0.0.1')) 'Do not send to loopback'
 Assert (!(Get-PrivateLanEndpoint '192.168.1.255')) 'Do not send to broadcast'
 Assert ((Get-DirectedPrivateBroadcast ([Net.IPAddress]'192.168.12.3') ([Net.IPAddress]'255.255.255.0')).ToString() -eq '192.168.12.255') 'Directed /24 private broadcast'
 Assert (!(Get-DirectedPrivateBroadcast ([Net.IPAddress]'8.8.8.9') ([Net.IPAddress]'255.255.255.0'))) 'No public broadcast'
 Assert (!(Get-DirectedPrivateBroadcast ([Net.IPAddress]'10.1.2.3') ([Net.IPAddress]'255.0.0.0'))) 'Reject broad /8 network'
 Assert (!(Get-DirectedPrivateBroadcast ([Net.IPAddress]'192.168.1.2') ([Net.IPAddress]'255.255.0.255'))) 'Reject non-contiguous mask'

 $refused=$false;try{New-ControllerPacket $b $session 'WAKE'|Out-Null}catch{$refused=$true}
 Assert $refused 'Unenrolled identity refused'
 Write-Host 'Controller protocol and DPAPI PASS'
}finally{if(Test-Path -LiteralPath $qa){Remove-Item -LiteralPath $qa -Recurse -Force}}
