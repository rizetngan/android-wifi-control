$ErrorActionPreference='Stop'
function ConvertFrom-AdbDevices([string[]]$Lines) {
 foreach($line in $Lines){
  if($line -match '^\s*(.+?)\s+(device|offline|unauthorized|no permissions)(?:\s+.*)?$' -and $line -notmatch '^List of devices'){
   [pscustomobject]@{Transport=$Matches[1];State=$Matches[2]}
  }
 }
}
function ConvertFrom-AdbMdns([string[]]$Lines) {
 foreach($line in $Lines){
  if($line -match '^\s*(.+?)\s+(_adb(?:-tls-(?:connect|pairing))?\._tcp\.?)\s+(\S+:\d+)\s*$'){
   [pscustomobject]@{Name=$Matches[1];Type=$Matches[2].TrimEnd('.');Address=$Matches[3]}
  }
 }
}
function Test-Endpoint([string]$Endpoint) {
 if($Endpoint -notmatch '^(?:\d{1,3}(?:\.\d{1,3}){3}|\[[0-9a-fA-F:%]+\]):(\d{1,5})$'){return $false}
 $port=[int]$Matches[1]; $ip=$null
 return ($port -ge 1 -and $port -le 65535 -and [Net.IPAddress]::TryParse($Endpoint.Substring(0,$Endpoint.LastIndexOf(':')).Trim('[',']'),[ref]$ip))
}
function Invoke-Adb([string]$Adb,[string[]]$Arguments,[int]$TimeoutMs=8000){
 $quoted=($Arguments|ForEach-Object{if($_ -match '["\r\n]'){throw 'Invalid argument'}; '"'+$_+'"'}) -join ' '
 $psi=New-Object Diagnostics.ProcessStartInfo
 $psi.FileName=$Adb;$psi.Arguments=$quoted;$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
 $psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
 $p=[Diagnostics.Process]::Start($psi)
 try{
  $out=$p.StandardOutput.ReadToEndAsync();$err=$p.StandardError.ReadToEndAsync()
  if(!$p.WaitForExit($TimeoutMs)){$p.Kill();throw 'ADB timeout'}
  $p.WaitForExit()
  if($p.ExitCode -ne 0){throw ($err.Result+$out.Result).Trim()}
  $out.Result
 }finally{$p.Dispose()}
}
function Test-TlsServiceIdentity([string]$Name,[string]$Serial){
 return [bool]($Serial -and $Name -match ('^adb-'+[regex]::Escape($Serial)+'(?:-|$|\s)'))
}
function Get-AndroidTransportKind([string]$Transport,[string]$Serial,[object[]]$TlsServices){
 # ADB may show the same authenticated wireless TLS connection as either a named
 # mDNS transport or its IP:dynamic-port alias. Only identify the latter when an
 # exact matching live TLS advertisement proves the endpoint and device identity.
 if($Transport -match '^(.+)\._adb-tls-connect\._tcp\.?$'){
  $name=$Matches[1]
  if(Test-TlsServiceIdentity $name $Serial){return 'TLS'}
 }
 if($Transport -match ':\d+$'){
  if($Transport -notmatch ':5555$' -and @($TlsServices|Where-Object {$_.Address -eq $Transport -and $_.Type -eq '_adb-tls-connect._tcp' -and (Test-TlsServiceIdentity $_.Name $Serial)}|Select-Object -ExpandProperty Name -Unique).Count -eq 1){return 'TLS'}
  return 'Wi-Fi'
 }
 return 'USB'
}
function Get-AndroidDevices([string]$Adb){
 $tls=@(Get-TlsServices $Adb)
 foreach($d in @(ConvertFrom-AdbDevices ((Invoke-Adb $Adb @('devices','-l')) -split '\r?\n'))){
  $map=@{}
  if($d.State -eq 'device'){
   try{foreach($line in ((Invoke-Adb $Adb @('-s',$d.Transport,'shell','getprop') 5000) -split '\r?\n')){
    if($line -match '^\[([^\]]+)\]: \[(.*)\]$'){$map[$Matches[1]]=$Matches[2]}
   }}catch{}
  }
  $serial=[string]$map['ro.serialno'];if(!$serial){$serial=[string]$map['ro.boot.serialno']}
  $kind=Get-AndroidTransportKind $d.Transport $serial $tls
  $mdns=''
  if($kind -eq 'TLS'){
   if($d.Transport -match '^(.+)\._adb-tls-connect\._tcp\.?$'){$mdns=$Matches[1]}
   else{$names=@($tls|Where-Object {$_.Address -eq $d.Transport -and (Test-TlsServiceIdentity $_.Name $serial)}|Select-Object -ExpandProperty Name -Unique);if($names.Count -eq 1){$mdns=$names[0]}}
  }
  [pscustomobject]@{MdnsName=$mdns;Serial=$serial;Brand=[string]$map['ro.product.manufacturer'];Model=[string]$map['ro.product.model'];Android=[string]$map['ro.build.version.release'];Transport=$d.Transport;State=$d.State;Kind=$kind}
 }
}
function Connect-AndroidEndpoint([string]$Adb,[string]$Endpoint){
 if(!(Test-Endpoint $Endpoint)){throw 'Use IP:port (IPv6 in brackets)'}
 $r=Invoke-Adb $Adb @('connect',$Endpoint)
 if($r -notmatch '(?im)^(?:already )?connected to '){throw $r.Trim()}
 $r.Trim()
}
function Pair-AndroidEndpoint([string]$Adb,[string]$Endpoint,[string]$Code){
 if(!(Test-Endpoint $Endpoint) -or $Code -notmatch '^\d{6}$'){throw 'Check pairing IP:port and six-digit code'}
 $r=Invoke-Adb $Adb @('pair',$Endpoint,$Code)
 if($r -notmatch 'Successfully paired'){throw $r.Trim()}
 $r.Trim()
}
function Get-TlsServices([string]$Adb){
 try{@(ConvertFrom-AdbMdns ((Invoke-Adb $Adb @('mdns','services') 3000) -split '\r?\n')|Where-Object {$_.Type -eq '_adb-tls-connect._tcp' -and $_.Address -notmatch ':5555$' -and (Test-Endpoint $_.Address)})}catch{}
}
function New-RememberedAndroidDevice($Device){
 if(!$Device -or $Device.State -ne 'device' -or !$Device.Serial){return}
 $name=if($Device.MdnsName){$Device.MdnsName}elseif($Device.Transport -match '^(.+)\._adb-tls-connect\._tcp\.?$'){$Matches[1]}else{''}
 $display=("$($Device.Brand) $($Device.Model)").Trim();if(!$display){$display=$Device.Display};if(!$display){$display=$Device.Serial}
 [pscustomobject]@{Serial=$Device.Serial;Display=$display;Android=$Device.Android;MdnsName=$name}
}
function Merge-RememberedAndroidDevice([object[]]$Saved,$Device){
 $item=New-RememberedAndroidDevice $Device
 if(!$item){return $Saved}
 $old=@($Saved|Where-Object Serial -eq $item.Serial)
 if(!$item.MdnsName -and $old.Count -eq 1){$item.MdnsName=$old[0].MdnsName}
 @($Saved|Where-Object Serial -ne $item.Serial)+@($item)
}
function Get-ExplicitConnectionDevice([string]$Adb,[string]$Action,[string]$Endpoint,[string]$Result){
 # Only remember the exact endpoint or authenticated pairing GUID, never an unrelated online device.
 $services=@(Get-TlsServices $Adb)
 if($Action -eq 'pair'){
  if($Result -notmatch '(?im)\[guid=([A-Za-z0-9_.-]+)\]'){return}
  $guid=$Matches[1]
  $targets=@($services|Where-Object Name -eq $guid)
  if($targets.Count -eq 1){try{$null=Connect-AndroidEndpoint $Adb $targets[0].Address}catch{}}
  $rows=@(Get-AndroidDevices $Adb|Where-Object {$_.State -eq 'device' -and $_.Serial -and ($_.Transport -eq ($guid+'._adb-tls-connect._tcp') -or ($targets.Count -eq 1 -and $_.Transport -eq $targets[0].Address)) -and $guid -match ('^adb-'+[regex]::Escape($_.Serial)+'(?:-|$)')})
 }elseif($Action -eq 'connect'){
  $names=@($services|Where-Object Address -eq $Endpoint|ForEach-Object {$_.Name+'._adb-tls-connect._tcp'})
  $rows=@(Get-AndroidDevices $Adb|Where-Object {$_.State -eq 'device' -and $_.Serial -and ($_.Transport -eq $Endpoint -or $_.Transport -in $names)})
 }else{return}
 $ids=@($rows|Select-Object -ExpandProperty Serial -Unique)
 if($ids.Count -eq 1){$rows|Sort-Object @{Expression={if($_.Kind -eq 'TLS'){0}else{1}}}|Select-Object -First 1}
}
function Restore-AndroidDevices([string]$Adb,[object[]]$Saved){
 $current=@(Get-AndroidDevices $Adb)
 $services=@(Get-TlsServices $Adb)
 foreach($d in $Saved){
  if(!$d.Serial -or @($current|Where-Object {$_.Serial -eq $d.Serial -and $_.State -eq 'device' -and $_.Kind -eq 'TLS'}).Count){continue}
   # Prefer a previously verified service GUID. If it changed, use only matching serial advertisements.
  $matches=@($services|Where-Object {(Test-TlsServiceIdentity $_.Name $d.Serial)}|Sort-Object @{Expression={if($d.MdnsName -and $_.Name -eq $d.MdnsName){0}else{1}}})
  $attempted=@{}
  foreach($service in $matches){
   if($attempted.ContainsKey($service.Address) -or $attempted.Count -ge 3){continue};$attempted[$service.Address]=$true
   try{
    $null=Connect-AndroidEndpoint $Adb $service.Address
    $current=@(Get-AndroidDevices $Adb)
    if(@($current|Where-Object {$_.Serial -eq $d.Serial -and $_.State -eq 'device' -and $_.Kind -eq 'TLS'}).Count){break}
   }catch{}
  }
 }
 Get-AndroidDevices $Adb
}
function Get-VerifiedAndroidTransport([string]$Adb,[string]$Transport,[string]$Serial){
 if(!$Transport -or !$Serial){throw 'Refresh and select an authorized device with a verified identifier.'}
 $actual=@(Get-AndroidDevices $Adb | Where-Object {$_.Transport -eq $Transport -and $_.State -eq 'device' -and $_.Serial -eq $Serial})
 if($actual.Count -ne 1){throw 'Device is no longer online or its identity changed. Refresh and retry.'}
 $actual[0]
}
function Wake-AndroidDevice([string]$Adb,[string]$Transport,[string]$Serial){
 $null=Get-VerifiedAndroidTransport $Adb $Transport $Serial
 $null=Invoke-Adb $Adb @('-s',$Transport,'shell','input','keyevent','KEYCODE_WAKEUP')
 # Use Android's ordinary keyguard dismissal request, which preserves credential checks.
 Start-Sleep -Milliseconds 350
 try{$null=Invoke-Adb $Adb @('-s',$Transport,'shell','wm','dismiss-keyguard');return $true}catch{return $false}
}
function Get-KeyboardMode([string]$Mode){
 # Preserve old sdk/uhid settings as the new computer mode; native is explicit.
 if($Mode -eq 'native'){return 'native'}
 return 'sdk'
}
function Get-ScrcpyLaunchSpec([string]$Scrcpy,[string]$Root,[string]$Mode){
 if((Get-KeyboardMode $Mode) -eq 'native'){
  return [pscustomobject]@{Args='--keyboard=disabled';Server=$null;Enhanced=$false;Label='设备键盘'}
 }
 $versionOutput=(& $Scrcpy --version 2>&1 | Out-String)
 $server=Join-Path $Root 'scrcpy-server-ime-5.0.1.jar'
 if($versionOutput -match '(?m)^scrcpy 5\.0\.1(?:\s|$)' -and (Test-Path -LiteralPath $server -PathType Leaf)){
  if((Get-FileHash -LiteralPath $server -Algorithm SHA256).Hash.ToLowerInvariant() -ne '180f21eb27a8e8f65db1ad76081bc5ee780b1659f19db2cfe78301f8d6cf025c'){throw '中文输入组件校验失败，请重新安装。'}
  return [pscustomobject]@{Args='--keyboard=sdk --prefer-text';Server=$server;Enhanced=$true;Label='电脑键鼠'}
 }
 return [pscustomobject]@{Args='--keyboard=sdk';Server=$null;Enhanced=$false;Label='电脑键鼠（中文直输需 scrcpy 5.0.1）'}
}
$script:CompanionPackage='com.rizetngan.androidwificontrol.companion'
$script:CompanionRelease=[version]'3.0.0'
function Get-CompanionAsset([string]$Root){
 $apk=Join-Path $Root 'android-wifi-control-companion-3.0.0.apk';$sha=$apk+'.sha256'
 if(!(Test-Path -LiteralPath $apk -PathType Leaf) -or !(Test-Path -LiteralPath $sha -PathType Leaf)){throw '安装包缺少设备助手。请重新下载完整套件。'}
 $line=(Get-Content -LiteralPath $sha -Raw -Encoding ASCII).Trim()
 if($line -notmatch '^([a-fA-F0-9]{64})\s+\*?android-wifi-control-companion-3\.0\.0\.apk$'){throw '设备助手校验清单无效。'}
 $expected=$Matches[1].ToLowerInvariant()
 if((Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected){throw '设备助手校验失败，未安装。'}
 return $apk
}
function Get-CompanionStatus([string]$Adb,[string]$Transport,[string]$Serial){
 $null=Get-VerifiedAndroidTransport $Adb $Transport $Serial
 $list=Invoke-Adb $Adb @('-s',$Transport,'shell','pm','list','packages',$script:CompanionPackage)
 if(@(($list -split '\r?\n')|Where-Object {$_.Trim() -eq ('package:'+$script:CompanionPackage)}).Count -eq 0){
  return [pscustomobject]@{Installed=$false;Version='';NeedsUpdate=$false;CanGrant=$false;Granted=$false}
 }
 $d=Invoke-Adb $Adb @('-s',$Transport,'shell','dumpsys','package',$script:CompanionPackage) 12000
 $name='';if($d -match '(?m)^\s*versionName=([^\r\n]+)'){$name=$Matches[1].Trim()}
 $version=$null;$parsed=[version]::TryParse($name,[ref]$version)
 $granted=($d -match '(?mi)^\s*android\.permission\.WRITE_SECURE_SETTINGS:\s*granted=true')
 $declared=($d -match '(?m)^\s*android\.permission\.WRITE_SECURE_SETTINGS(?:\s|:|$)')
 [pscustomobject]@{Installed=$true;Version=$name;NeedsUpdate=($parsed -and $version -lt $script:CompanionRelease);CanGrant=$declared;Granted=$granted}
}
function Install-Companion([string]$Adb,[string]$Transport,[string]$Serial,[string]$Root){
 $apk=Get-CompanionAsset $Root;$current=Get-CompanionStatus $Adb $Transport $Serial
 if($current.Installed -and !$current.NeedsUpdate){throw '设备助手已安装当前版本或更高版本，无需重复安装。'}
 $null=Get-VerifiedAndroidTransport $Adb $Transport $Serial
 $r=Invoke-Adb $Adb @('-s',$Transport,'install','-r',$apk) 120000
 if($r -notmatch '(?im)^Success\s*$'){throw '设备助手未安装，请查看设备系统提示。'}
 $state=Get-CompanionStatus $Adb $Transport $Serial
 if(!$state.Installed -or $state.NeedsUpdate){throw '安装后的设备助手版本验证失败。'}
 return $state
}
function Send-CompanionToDownloads([string]$Adb,[string]$Transport,[string]$Serial,[string]$Root){
 $apk=Get-CompanionAsset $Root
 $null=Get-VerifiedAndroidTransport $Adb $Transport $Serial
 $name='Android-WiFi-Control-Companion-'+[guid]::NewGuid().ToString('N').Substring(0,8)+'.apk'
 $dest='/sdcard/Download/'+$name
 $null=Invoke-Adb $Adb @('-s',$Transport,'push',$apk,$dest) 120000
 $check=Invoke-Adb $Adb @('-s',$Transport,'shell','sha256sum',$dest)
 if($check -notmatch '^([a-fA-F0-9]{64})\s' -or $Matches[1].ToLowerInvariant() -ne (Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash.ToLowerInvariant()){throw '设备文件未通过验证，请勿安装。'}
 return $name
}
function Open-Companion([string]$Adb,[string]$Transport,[string]$Serial){
 $state=Get-CompanionStatus $Adb $Transport $Serial
 if(!$state.Installed){throw '请先安装设备助手。'}
 $r=Invoke-Adb $Adb @('-s',$Transport,'shell','am','start','-W','-n',($script:CompanionPackage+'/.MainActivity')) 15000
 if($r -match '(?im)^Error:|^Exception'){throw '无法打开设备助手，请在设备上打开。'}
 return $state
}
function Grant-CompanionWirelessPermission([string]$Adb,[string]$Transport,[string]$Serial,[switch]$UserConfirmed){
 if(!$UserConfirmed){throw '请先明确授权无线连接保活权限。'}
 $state=Get-CompanionStatus $Adb $Transport $Serial
 if(!$state.Installed -or !$state.CanGrant){throw '设备助手没有声明无线连接保活权限。'}
 if(!$state.Granted){
  $null=Get-VerifiedAndroidTransport $Adb $Transport $Serial
  $null=Invoke-Adb $Adb @('-s',$Transport,'shell','pm','grant',$script:CompanionPackage,'android.permission.WRITE_SECURE_SETTINGS')
  $state=Get-CompanionStatus $Adb $Transport $Serial
  if(!$state.Granted){throw '系统未授予权限。请查看设备系统提示；不会绕过系统限制。'}
 }
 return $state
}
Export-ModuleMember -Function *
