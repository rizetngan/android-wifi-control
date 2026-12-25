$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot '..\AndroidControl.psm1') -Force
$module=Get-Module AndroidControl
& $module {
 function Assert($condition,$message){if(!$condition){throw $message}}
 $script:fakeSerial='SERIAL123'
 $script:fakeGuid='adb-SERIAL123-AbCd'
 $script:fakeConnected=$false
 $script:fakeFallback=$false
 $script:fakeNoServices=$false
 $script:fakePort=37173
 $script:connectAttempts=@()
 function Get-AndroidDevices([string]$Adb){
  if($script:fakeFallback){[pscustomobject]@{Transport='192.0.2.10:5555';Serial=$script:fakeSerial;State='device';Kind='Wi-Fi';Brand='Honor';Model='ROD-W09';Android='14'}}
  if($script:fakeConnected){[pscustomobject]@{Transport=($script:fakeGuid+'._adb-tls-connect._tcp');Serial=$script:fakeSerial;State='device';Kind='TLS';Brand='Honor';Model='ROD-W09';Android='14'}}
 }
 function Get-TlsServices([string]$Adb){
  [pscustomobject]@{Name='adb-UNRELATED-Other';Type='_adb-tls-connect._tcp';Address='192.0.2.14:41234'}
  if(!$script:fakeNoServices){[pscustomobject]@{Name=$script:fakeGuid;Type='_adb-tls-connect._tcp';Address=('192.0.2.10:'+$script:fakePort)}}
 }
 function Connect-AndroidEndpoint([string]$Adb,[string]$Endpoint){
  $script:connectAttempts+= $Endpoint
  if($Endpoint -eq ('192.0.2.10:'+$script:fakePort)){$script:fakeConnected=$true;return "connected to $Endpoint"}
  throw 'Unexpected connection attempt'
 }
 $script:fakeConnected=$true
 $saved=@(Merge-RememberedAndroidDevice @() (@(Get-AndroidDevices 'fake')[0]))
 Assert ($saved.Count -eq 1 -and $saved[0].Serial -eq $script:fakeSerial -and $saved[0].MdnsName -eq $script:fakeGuid) 'Verified device automatically remembered'
 $script:fakeConnected=$false;$script:fakePort=49231
 $r=@(Restore-AndroidDevices 'fake' $saved)
 Assert ($r.Count -eq 1 -and $r[0].Serial -eq $script:fakeSerial) 'Reconnected saved device on republished TLS port'
 Assert ($script:connectAttempts.Count -eq 1 -and $script:connectAttempts[0] -eq '192.0.2.10:49231') 'Only matching TLS service attempted'
 $script:fakeConnected=$false;$script:connectAttempts=@()
 $r=@(Restore-AndroidDevices 'fake' @())
 Assert ($r.Count -eq 0 -and $script:connectAttempts.Count -eq 0) 'No unpaired scan or reconnect attempts'
 $script:fakeConnected=$true
 $unrelated=Get-ExplicitConnectionDevice 'fake' 'connect' '192.0.2.14:41234' 'connected'
 Assert (!$unrelated) 'Unrelated explicit connection does not remember other online device'
 $r=Get-ExplicitConnectionDevice 'fake' 'connect' ('192.0.2.10:'+$script:fakePort) 'connected'
 Assert ($r.Serial -eq $script:fakeSerial) 'Explicit connect exact endpoint maps to verified serial'
 $script:fakeConnected=$false;$script:connectAttempts=@()
 $r=Get-ExplicitConnectionDevice 'fake' 'pair' '192.0.2.10:11111' ('Successfully paired to 192.0.2.10:11111 [guid='+$script:fakeGuid+']')
 Assert ($r.Serial -eq $script:fakeSerial -and $script:connectAttempts.Count -eq 1) 'Pair GUID resolves verified current transport'
 # A manual fixed-port fallback must not prevent reconnection of the paired TLS service.
 $script:fakeConnected=$false;$script:fakeFallback=$true;$script:connectAttempts=@()
 $r=@(Restore-AndroidDevices 'fake' $saved)
 Assert (@($r|Where-Object Kind -eq 'TLS').Count -eq 1 -and $script:connectAttempts.Count -eq 1) 'Fixed 5555 cannot mask TLS reconnect'
 $script:fakeConnected=$false;$script:fakeNoServices=$true;$script:connectAttempts=@()
 $r=@(Restore-AndroidDevices 'fake' $saved)
 Assert ($r.Count -eq 1 -and $r[0].Kind -eq 'Wi-Fi' -and $script:connectAttempts.Count -eq 0) 'No matching advertisement: preserve fallback without probing'
 $script:fakeNoServices=$false
 $tls=@(Get-TlsServices 'fake')
 Assert ((Get-AndroidTransportKind ('192.0.2.10:'+$script:fakePort) $script:fakeSerial $tls) -eq 'TLS') 'Exact advertised dynamic IP alias classified as TLS'
 Assert ((Get-AndroidTransportKind '192.0.2.10:5555' $script:fakeSerial $tls) -eq 'Wi-Fi') 'Fixed 5555 not classified TLS'
 Assert ((Get-AndroidTransportKind ('192.0.2.10:'+$script:fakePort) 'UNRELATED' $tls) -eq 'Wi-Fi') 'Alias requires matching verified serial'
 Assert ((Get-AndroidTransportKind ($script:fakeGuid+'._adb-tls-connect._tcp') $script:fakeSerial @()) -eq 'TLS') 'Authenticated named TLS remains preferred'
 Write-Output 'Reconnect tests PASS'
}
