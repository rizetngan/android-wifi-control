$ErrorActionPreference='Stop'
$script:manifestPath=Join-Path $PSScriptRoot 'runtime-manifest.json'
function Get-RuntimeManifest {
 $m=Get-Content -LiteralPath $script:manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
 if($m.version -ne '5.0.1' -or $m.archive -ne 'scrcpy-win64-v5.0.1.zip' -or $m.archiveSha256 -ne 'b12a2c4ee8be317422451fc7dcf8ee20a71b5ea7ef9ad73ddd825a25316227a5'){throw '内置连接组件清单无效。请重新安装。'}
 return $m
}
function Get-ManagedRuntimePath([string]$Base) {
 if(!$Base){$Base=Join-Path $env:LOCALAPPDATA 'AndroidWiFiControlSuite/Runtime'}
 Join-Path $Base 'scrcpy-win64-v5.0.1'
}
function Test-ManagedRuntime([string]$Directory) {
 if(!$Directory -or !(Test-Path -LiteralPath $Directory -PathType Container)){return $false}
 try{
  if(((Get-Item -LiteralPath $Directory).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){return $false}
  $m=Get-RuntimeManifest
  foreach($file in $m.files.PSObject.Properties){
   if($file.Name -notmatch '^[A-Za-z0-9_.-]+$' -or $file.Name -in @('.','..')){return $false}
   $p=Join-Path $Directory $file.Name
   if(!(Test-Path -LiteralPath $p -PathType Leaf)){return $false}
   if(((Get-Item -LiteralPath $p).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){return $false}
   if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $file.Value){return $false}
  }
  $expected=@($m.files.PSObject.Properties.Name)
  foreach($item in Get-ChildItem -LiteralPath $Directory -Force){if($item.PSIsContainer -or $item.Name -notin $expected){return $false}}
  return $true
 }catch{return $false}
}
function Install-ManagedRuntime([string]$Base,[string]$ArchiveForTest) {
 $dest=Get-ManagedRuntimePath $Base
 if(Test-ManagedRuntime $dest){return $dest}
 if(Test-Path -LiteralPath $dest){throw '连接组件校验未通过。请在设置中修复组件，原有文件未被覆盖。'}
 $m=Get-RuntimeManifest;$parent=Split-Path -Parent $dest
 New-Item -Path $parent -ItemType Directory -Force|Out-Null
 $stage=Join-Path $parent ('.download-'+[guid]::NewGuid().ToString('N'))
 New-Item -Path $stage -ItemType Directory|Out-Null
 try{
  $zip=Join-Path $stage $m.archive
  if($ArchiveForTest){Copy-Item -LiteralPath $ArchiveForTest -Destination $zip}
  else{
   [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
   Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/Genymobile/scrcpy/releases/download/v5.0.1/scrcpy-win64-v5.0.1.zip' -OutFile $zip -TimeoutSec 180
  }
  if((Get-Item -LiteralPath $zip).Length -ne [long]$m.archiveBytes -or (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant() -ne $m.archiveSha256){throw '连接组件 SHA-256 校验失败，未安装。'}
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $outDir=Join-Path $stage 'runtime';New-Item -Path $outDir -ItemType Directory|Out-Null
  $root='scrcpy-win64-v5.0.1/';$archive=[IO.Compression.ZipFile]::OpenRead($zip)
  try{
   $seen=@{}
   foreach($entry in $archive.Entries){
    if($entry.FullName -eq $root){continue}
    if(!$entry.FullName.StartsWith($root,[StringComparison]::Ordinal)){throw '连接组件压缩包结构异常。'}
    $name=$entry.FullName.Substring($root.Length)
    if($name -notmatch '^[A-Za-z0-9_.-]+$' -or $name -in @('.','..') -or !$m.files.PSObject.Properties[$name] -or $seen.ContainsKey($name)){throw '连接组件压缩包包含异常文件。'}
    $seen[$name]=$true
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $outDir $name),$false)
   }
  }finally{$archive.Dispose()}
  if(!(Test-ManagedRuntime $outDir)){throw '解压组件完整性验证失败，未安装。'}
  try{[IO.Directory]::Move($outDir,$dest)}catch{if(!(Test-ManagedRuntime $dest)){throw}}
  if(!(Test-ManagedRuntime $dest)){throw '连接组件完整性验证失败。'}
  return $dest
 }finally{if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}}
}
Export-ModuleMember -Function Get-RuntimeManifest,Get-ManagedRuntimePath,Test-ManagedRuntime,Install-ManagedRuntime
