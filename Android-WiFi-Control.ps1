param([string]$ScrcpyDir,[string]$DataDir,[switch]$SmokeTest,[switch]$IntegrationTest,[switch]$NoMigration,[switch]$NoUpdate)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Windows.Forms
Import-Module (Join-Path $PSScriptRoot 'AndroidControl.psm1') -Force -DisableNameChecking
$root=$PSScriptRoot
$appVersion=[version]'3.0.0'
Import-Module (Join-Path $root 'Runtime.psm1') -Force
Import-Module (Join-Path $root 'Controller.psm1') -Force
if(!$DataDir){$DataDir=Join-Path $env:LOCALAPPDATA 'AndroidWiFiControlSuite'}
$local=Join-Path $DataDir 'android.local.json'
$managed=Get-ManagedRuntimePath (Join-Path $DataDir 'Runtime')
$settings=[ordered]@{scrcpyDir='';legacyScrcpyDir='';devices=@();autoReconnect=$true;keyboardMode='sdk'}
$script:settingsWarning='';$script:settingsInvalid=$false
$candidates=@($local)
if(!$NoMigration){$candidates+=@((Join-Path $root 'android.local.json'),(Join-Path $env:LOCALAPPDATA 'Programs/AndroidWiFiControl/android.local.json'))}
foreach($candidate in $candidates){
 if(!(Test-Path -LiteralPath $candidate -PathType Leaf)){continue}
 try{
  $c=Get-Content -LiteralPath $candidate -Raw -Encoding UTF8|ConvertFrom-Json
  foreach($key in @('scrcpyDir','legacyScrcpyDir','devices','autoReconnect')){if($c.PSObject.Properties[$key]){$settings[$key]=$c.$key}}
  break
 }catch{$script:settingsWarning='旧设置无法读取，已保留原文件。';if($candidate -eq $local){$script:settingsInvalid=$true;break}}
}
$script:legacyDir=if($settings.legacyScrcpyDir){$settings.legacyScrcpyDir}else{$settings.scrcpyDir}
$settings.legacyScrcpyDir=$script:legacyDir
$script:explicitRuntime=[bool]$ScrcpyDir
if($ScrcpyDir){$settings.scrcpyDir=$ScrcpyDir}
elseif(!$SmokeTest -and (Test-ManagedRuntime $managed)){$settings.scrcpyDir=$managed}
elseif(!$SmokeTest -and (Test-ManagedRuntime $script:legacyDir)){$settings.scrcpyDir=$script:legacyDir}
else{$settings.scrcpyDir=''}
function Save-Settings{
 if($SmokeTest -or $IntegrationTest -or $script:settingsInvalid){return}
 New-Item -Path $DataDir -ItemType Directory -Force|Out-Null
 $tmp=Join-Path $DataDir ('.settings-'+[guid]::NewGuid().ToString('N')+'.json')
 $backup=Join-Path $DataDir ('.settings-'+[guid]::NewGuid().ToString('N')+'.backup');$replaced=$false
 try{$settings|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $tmp -Encoding UTF8
 if(Test-Path -LiteralPath $local){[IO.File]::Replace($tmp,$local,$backup);$replaced=$true}else{[IO.File]::Move($tmp,$local)}}
 finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}
 if($replaced -and (Test-Path -LiteralPath $backup)){Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue}}
}
[xml]$xml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Android WiFi Control" Width="940" Height="620" MinWidth="850" MinHeight="530" Background="#F4F5F7" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI, Microsoft YaHei UI" FontSize="14">
<Window.Resources><Style TargetType="Button"><Setter Property="Padding" Value="14,8"/><Setter Property="Margin" Value="0,0,8,0"/><Setter Property="Background" Value="White"/><Setter Property="BorderBrush" Value="#D5D9E1"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button"><Border x:Name="Bd" CornerRadius="7" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.8"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="Bd" Property="Opacity" Value="0.45"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style></Window.Resources>
<Grid Margin="26"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
<DockPanel Margin="0,0,0,18"><StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center"><Button x:Name="Folder" Content="设置" ToolTip="连接组件和高级设置"/></StackPanel><StackPanel><TextBlock Text="Android WiFi Control" FontSize="28" FontWeight="SemiBold" Foreground="#1C2635"/><TextBlock x:Name="Location" FontSize="12" Foreground="#667085" Margin="0,4,0,0"/></StackPanel></DockPanel>
<Border Grid.Row="1" Background="White" CornerRadius="10" Padding="16" Margin="0,0,0,12" BorderBrush="#E0E4EA" BorderThickness="1"><StackPanel><TextBlock Text="添加设备" FontWeight="SemiBold" Margin="0,0,0,10"/><WrapPanel><ComboBox x:Name="Endpoint" IsEditable="True" Width="220" Padding="6,7" Margin="0,0,8,0" ToolTip="IP:端口（下拉显示局域网发现地址）" AutomationProperties.Name="连接或配对地址"/><PasswordBox x:Name="Code" Width="100" Padding="9,7" Margin="0,0,8,0" MaxLength="6" ToolTip="六位配对码" AutomationProperties.Name="配对码"/><Button x:Name="Pair" Content="配对"/><Button x:Name="Connect" Content="连接"/><Button x:Name="Refresh" Content="刷新"/></WrapPanel><TextBlock Text="首次使用：在 Android 开发者选项打开无线调试，选择配对码配对，然后输入地址与六位码。已配对设备自动发现重连；打开控制后自动记住该设备。" Foreground="#667085" FontSize="12" TextWrapping="Wrap" Margin="0,10,0,0"/></StackPanel></Border>
<Border Grid.Row="2" Background="White" CornerRadius="10" Padding="14" BorderBrush="#E0E4EA" BorderThickness="1"><DockPanel><TextBlock Text="我的设备" FontWeight="SemiBold" FontSize="16" DockPanel.Dock="Top" Margin="0,0,0,12"/><ListView x:Name="Devices" BorderThickness="0" SelectionMode="Single"><ListView.View><GridView><GridViewColumn Header="设备" Width="170" DisplayMemberBinding="{Binding Display}"/><GridViewColumn Header="Android" Width="75" DisplayMemberBinding="{Binding Android}"/><GridViewColumn Header="连接方式" Width="85" DisplayMemberBinding="{Binding Kind}"/><GridViewColumn Header="状态" Width="100" DisplayMemberBinding="{Binding Status}"/><GridViewColumn Header="设备标识" Width="210" DisplayMemberBinding="{Binding Identity}"/></GridView></ListView.View></ListView></DockPanel></Border>
<DockPanel Grid.Row="3" Margin="0,14,0,10"><CheckBox x:Name="Auto" Content="自动恢复已连接设备" DockPanel.Dock="Right" VerticalAlignment="Center"/><WrapPanel><Button x:Name="Open" Content="打开控制" Background="#275DDD" Foreground="White" BorderBrush="#275DDD"/><Button x:Name="Wake" Content="唤醒 / 解锁" ToolTip="唤醒屏幕并打开系统解锁界面；如需密码请手动输入。"/><Button x:Name="Companion" Content="设备助手" ToolTip="安装、打开或检查 Android 设备助手"/><Button x:Name="Forget" Content="移除记录"/><Button x:Name="Guide" Content="连接帮助"/></WrapPanel></DockPanel>
<TextBlock Grid.Row="4" x:Name="Status" Foreground="#536174" FontSize="12" TextWrapping="Wrap" Text="就绪"/>
</Grid></Window>
'@
$win=[Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))
foreach($name in @('Folder','Location','Endpoint','Code','Pair','Connect','Refresh','Devices','Auto','Open','Wake','Companion','Forget','Guide','Status')){Set-Variable -Name $name -Value $win.FindName($name)}
$Auto.IsChecked=$settings.autoReconnect
$script:job=$null;$script:jobKind='';$script:busy=$false;$script:nextScan=[DateTime]::UtcNow;$script:runtimeAttempted=$false;$script:assistantOpen=$false;$script:startupWakeDone=$false;$script:sessions=@{};$script:pendingLeases=@()
function Get-AdbPath{if($settings.scrcpyDir){$p=Join-Path $settings.scrcpyDir 'adb.exe';if((Test-Path $p) -and (Test-Path (Join-Path $settings.scrcpyDir 'scrcpy.exe'))){return $p}}}
function Update-Location{$Location.Text=if(Get-AdbPath){'连接组件已就绪 · v'+$appVersion}else{'首次使用将自动准备连接组件'}}
function Set-Busy([bool]$busy){$script:busy=$busy;$ready=[bool](Get-AdbPath);$Folder.IsEnabled=!$busy;foreach($b in @($Pair,$Connect,$Refresh,$Open,$Wake,$Companion,$Forget)){$b.IsEnabled=(!$busy -and $ready)}}
function Update-List($rows){
 $selected=$Devices.SelectedItem;$items=@();$seen=@{}
 foreach($d in @($rows|Sort-Object @{Expression={if($_.Kind -eq 'TLS'){0}elseif($_.Kind -eq 'USB'){1}else{2}}})){
  if(!$d){continue};$key=if($d.Serial){$d.Serial}else{$d.Transport}
  if($seen.ContainsKey($key)){continue};$seen[$key]=$true
  $display=("$($d.Brand) $($d.Model)").Trim();if(!$display){$display=$d.Transport}
  $items += [pscustomobject]@{Display=$display;Android=$d.Android;Kind=$d.Kind;Status=if($d.State -eq 'device'){'已连接'}else{$d.State};Identity=$key;Serial=$d.Serial;Transport=$d.Transport;State=$d.State}
 }
 foreach($d in @($settings.devices)){if($d.Serial -and !$seen.ContainsKey($d.Serial)){$items += [pscustomobject]@{Display=$d.Display;Android=$d.Android;Kind='—';Status='未连接';Identity=$d.Serial;Serial=$d.Serial;Transport='';State='offline'}}}
 $Devices.ItemsSource=@($items)
 if($selected){$match=@($items|Where-Object Identity -eq $selected.Identity);if($match.Count){$Devices.SelectedItem=$match[0]}}
 if(!$Devices.SelectedItem -and $items.Count){$Devices.SelectedIndex=0}
}
function Start-RuntimeSetup([switch]$Repair){
 if($script:busy){return}
 if($Repair -and (Test-Path -LiteralPath $managed) -and !(Test-ManagedRuntime $managed)){
  if(Get-Process scrcpy -ErrorAction SilentlyContinue){$Status.Text='请先关闭投屏窗口，再修复连接组件。';return}
  if([System.Windows.MessageBox]::Show($win,'重新下载官方连接组件？旧目录将备份保留，设备和设置不会删除。','修复连接组件','YesNo','Question') -ne 'Yes'){return}
  try{[IO.Directory]::Move($managed,($managed+'.backup-'+[guid]::NewGuid().ToString('N')))}catch{$Status.Text='无法备份旧组件：'+$_.Exception.Message;return}
 }
 $script:runtimeAttempted=$true;Set-Busy $true;$Status.Text='正在自动下载并校验官方连接组件…';$Location.Text='连接组件准备中'
 $script:jobKind='runtime'
 $script:job=Start-Job -ArgumentList (Join-Path $root 'Runtime.psm1'),(Join-Path $DataDir 'Runtime') -ScriptBlock {
  param($module,$base);$ErrorActionPreference='Stop';Import-Module $module -Force;Install-ManagedRuntime $base
 }
}
function Start-Action([string]$action,[string]$address='',[string]$code=''){
 if($script:busy){return};$adb=Get-AdbPath;if(!$adb){$Status.Text='连接组件尚未就绪。请在设置中自动配置。';return}
 Set-Busy $true;$script:jobKind=$action
 $Status.Text=switch($action){'wake'{'正在唤醒设备…'} 'companion-status'{'正在检查设备助手…'} 'companion-install'{'正在安装设备助手，请留意设备系统提示…'} 'companion-send'{'正在发送安装文件…'} 'companion-open'{'正在打开设备助手…'} 'companion-grant'{'正在处理你确认的无线连接保活权限…'} 'controller-enroll'{'正在注册此电脑…'} 'wake-connect'{'正在请求设备恢复无线连接，请稍候…'} default{'正在检查设备…'}}
 $saved=ConvertTo-Json -InputObject @($settings.devices) -Depth 5 -Compress
 $pending=ConvertTo-Json -InputObject @($script:pendingLeases) -Depth 3 -Compress
 $startupWake=($action -eq 'scan' -and !$script:startupWakeDone -and [bool]$Auto.IsChecked -and !$IntegrationTest)
 if($startupWake){$script:startupWakeDone=$true}
 $script:job=Start-Job -ArgumentList (Join-Path $root 'AndroidControl.psm1'),$adb,$action,$address,$code,$saved,([bool]$Auto.IsChecked),$root,$DataDir,$startupWake,$pending -ScriptBlock {
  param($module,$adb,$action,$address,$code,$saved,$auto,$root,$dataDir,$startupWake,$pending)
  $ErrorActionPreference='Stop';Import-Module $module -Force -DisableNameChecking;$msg='';$assistantState=$null;$remembered=$null;$openSerial='';$sentWake=$false;$newLeases=@()
  Import-Module (Join-Path $root 'Controller.psm1') -Force
  if($action -eq 'pair'){$msg=Pair-AndroidEndpoint $adb $address $code;$remembered=Get-ExplicitConnectionDevice $adb 'pair' $address $msg}
  if($action -eq 'connect'){$msg=Connect-AndroidEndpoint $adb $address;$remembered=Get-ExplicitConnectionDevice $adb 'connect' $address $msg}
  if($action -eq 'wake'){$requested=Wake-AndroidDevice $adb $address $code;$msg=if($requested){'已请求系统解锁。如需密码，请在设备解锁界面手动输入。'}else{'已唤醒；请在设备上完成解锁。'}}
  if($action -eq 'companion-status'){$assistantState=Get-CompanionStatus $adb $address $code}
  if($action -eq 'companion-install'){
   try{$assistantState=Install-Companion $adb $address $code $root;$msg='设备助手安装完成。'}
   catch{$msg='系统未完成安装：'+$_.Exception.Message;$assistantState=Get-CompanionStatus $adb $address $code;$assistantState|Add-Member -NotePropertyName InstallFailed -NotePropertyValue $true -Force}
  }
  if($action -eq 'companion-send'){$file=Send-CompanionToDownloads $adb $address $code $root;$msg='已发送并校验。请在设备「文件管理」→ 下载中点击 '+$file+'，由系统确认安装。'}
  if($action -eq 'companion-open'){$null=Open-Companion $adb $address $code;$msg='设备助手已打开，请在设备上按需启用功能。'}
  if($action -eq 'companion-grant'){$assistantState=Grant-CompanionWirelessPermission $adb $address $code -UserConfirmed;$msg='权限已授予；是否开启保活仍由设备助手内的用户选择决定。'}
  if($action -eq 'controller-enroll'){
   $null=Register-Controller $dataDir $adb $address $code -UserConfirmed
   $assistantState=Get-CompanionStatus $adb $address $code;$msg='当前电脑已注册按需连接。'
  }
  $list=@(ConvertFrom-Json $saved)
  if($action -eq 'wake-connect' -or $startupWake){
   $initial=@(Get-AndroidDevices $adb)
   $targets=if($action -eq 'wake-connect'){@($list|Where-Object Serial -eq $code)}else{@($list)}
   foreach($target in $targets){
    if(!$target.Serial -or @($initial|Where-Object {$_.Serial -eq $target.Serial -and $_.State -eq 'device' -and $_.Kind -eq 'TLS'}).Count){continue}
    try{
     $oldLease=Get-PendingControllerLease @(ConvertFrom-Json $pending) $target.Serial
     if(!$oldLease){$oldLease=Get-StoredPendingControllerLease $dataDir $target.Serial}
     $lease=if($oldLease){$oldLease.Session}else{New-ControllerId}
     if(Send-ControllerAction $dataDir $target.Serial $lease 'WAKE'){
      $sentWake=$true
      $issued=if($oldLease){[long]$oldLease.IssuedMs}else{[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()}
      Set-StoredPendingControllerLease $dataDir $target.Serial $lease $issued
      $newLeases+= [pscustomobject]@{Serial=$target.Serial;Session=$lease;IssuedMs=$issued}
     }
    }catch{}
   }
   if($action -eq 'wake-connect'){
    $deadline=[DateTime]::UtcNow.AddSeconds(30)
    do{
     $rows=@(Restore-AndroidDevices $adb $targets)
     if(@($rows|Where-Object {$_.Serial -eq $code -and $_.State -eq 'device' -and $_.Kind -eq 'TLS'}).Count){$openSerial=$code;break}
     Start-Sleep -Milliseconds 1500
    }while($sentWake -and [DateTime]::UtcNow -lt $deadline)
    $msg=if($openSerial){'已恢复设备安全连接。'}else{'尚未检测到设备的安全无线连接。请确认设备助手已启用、设备在同一可信 Wi-Fi；若息屏后连接失败，请检查设备助手的系统后台活动权限，或使用系统无线调试连接。'}
   }
  }
  $rows=if($auto -and $list.Count){@(Restore-AndroidDevices $adb $list)}else{@(Get-AndroidDevices $adb)}
  if($assistantState){$enrolled=$false;try{$rec=Get-ControllerRecord $dataDir $code;$enrolled=[bool]($rec -and $rec.Enrolled)}catch{};$assistantState|Add-Member -NotePropertyName Enrolled -NotePropertyValue $enrolled -Force}
  $tls=@(Get-TlsServices $adb)
  foreach($row in @($rows|Where-Object {$_.Kind -eq 'TLS' -and $_.State -eq 'device'})){try{Update-ControllerEndpoint $dataDir $row $tls}catch{}}
  try{$services=@(ConvertFrom-AdbMdns ((Invoke-Adb $adb @('mdns','services')) -split '\r?\n'))}catch{$services=@()}; [pscustomobject]@{Message=$msg;Rows=@($rows);Services=@($services);Assistant=$assistantState;Remembered=$remembered;OpenSerial=$openSerial;PendingLeases=@($newLeases);TargetTransport=$address;TargetSerial=$code}
 }
}
function Show-CompanionDialog($state,[string]$transport,[string]$serial){
 $dialog=New-Object Windows.Window
 $dialog.Title='设备助手';$dialog.Width=470;$dialog.SizeToContent='Height';$dialog.ResizeMode='NoResize';$dialog.WindowStartupLocation='CenterOwner';$dialog.Owner=$win;$dialog.FontFamily='Segoe UI, Microsoft YaHei UI';$dialog.Background='#F4F5F7';$dialog.FontSize=14
 $panel=New-Object Windows.Controls.StackPanel;$panel.Margin='24'
 $title=New-Object Windows.Controls.TextBlock;$title.Text='设备助手';$title.FontSize=23;$title.FontWeight='SemiBold';$panel.Children.Add($title)|Out-Null
 $body=New-Object Windows.Controls.TextBlock
 $body.Text=if($state.Installed){'已安装 · '+$state.Version+$(if($state.Granted){' · 连接保活权限已准备'}else{' · 连接保活权限未准备'})}else{'尚未安装。设备助手将无线连接恢复和系统权限引导整合到一个应用。'}
 if($state.InstallFailed){$body.Text+=' 系统未完成安装，可将 APK 发送到设备下载目录，由你在文件管理中确认安装。'}
 if($state.Enrolled){$body.Text+=' · 此电脑已注册按需连接'}
 $body.TextWrapping='Wrap';$body.Margin='0,10,0,14';$body.Foreground='#536174';$panel.Children.Add($body)|Out-Null
 $hint=New-Object Windows.Controls.TextBlock;$hint.Text='连接保活需在设备助手中主动启用。首次注册时请保持设备亮屏、设备助手在前台，直到电脑确认注册成功。';$hint.TextWrapping='Wrap';$hint.Margin='0,0,0,12';$panel.Children.Add($hint)|Out-Null
 if($state.Installed -and !$state.NeedsUpdate){
  $hint.Text+="`n`n若荣耀设备息屏后连接失败，可在系统的设备助手应用详情 → 耗电详情 → 启动管理，关闭此应用的自动管理，再允许后台活动。其他系统设置无需改变。"
 }
 if(!$state.Installed -or $state.NeedsUpdate){
  $primary=New-Object Windows.Controls.Button;$primary.Content=if($state.Installed){'更新设备助手'}else{'安装设备助手'};$primary.Padding='10';$primary.Margin='0,0,0,8';$primary.Background='#275DDD';$primary.Foreground='White';$primary.Tag='companion-install'
  $primary.Add_Click({$w=[Windows.Window]::GetWindow($this);$w.Tag=$this.Tag;$w.Close()});$panel.Children.Add($primary)|Out-Null
 }
 if($state.InstallFailed){
  $sendBtn=New-Object Windows.Controls.Button;$sendBtn.Content='发送 APK 到设备下载目录';$sendBtn.Tag='companion-send';$sendBtn.Padding='10';$sendBtn.Margin='0,0,0,8'
  $sendBtn.Add_Click({$w=[Windows.Window]::GetWindow($this);$w.Tag=$this.Tag;$w.Close()});$panel.Children.Add($sendBtn)|Out-Null
 }
 if($state.Installed -and !$state.NeedsUpdate){
  if($state.CanGrant -and !$state.Granted){
   $grant=New-Object Windows.Controls.Button;$grant.Content='授权连接保活（按需）';$grant.Tag='companion-grant';$grant.Padding='10';$grant.Margin='0,0,0,8';$grant.Background='#275DDD';$grant.Foreground='White'
   $grant.Add_Click({$w=[Windows.Window]::GetWindow($this)
    if([System.Windows.MessageBox]::Show($w,'连接保活需要授予该设备助手修改 Android 系统调试设置的权限。此操作不会开启保活，也不会授予其他应用权限。是否授权当前选中的设备？','授权连接保活','YesNo','Question') -eq 'Yes'){$w.Tag=$this.Tag;$w.Close()}
   });$panel.Children.Add($grant)|Out-Null
  }else{
   $openBtn=New-Object Windows.Controls.Button;$openBtn.Content=if($state.Enrolled){'打开设备助手'}else{'打开设备助手，启用按需连接'};$openBtn.Tag='companion-open';$openBtn.Padding='10';$openBtn.Margin='0,0,0,8';$openBtn.Background='#275DDD';$openBtn.Foreground='White'
   $openBtn.Add_Click({$w=[Windows.Window]::GetWindow($this);$w.Tag=$this.Tag;$w.Close()});$panel.Children.Add($openBtn)|Out-Null
   if(!$state.Enrolled){
    $enroll=New-Object Windows.Controls.Button;$enroll.Content='已完成设备设置 · 注册此电脑';$enroll.Tag='controller-enroll';$enroll.Padding='10';$enroll.Margin='0,0,0,8'
    $enroll.Add_Click({$w=[Windows.Window]::GetWindow($this)
     if([System.Windows.MessageBox]::Show($w,'确认设备已亮屏、设备助手在前台，已启用按需连接并信任当前 Wi-Fi。此电脑将登记独立加密身份，仅在需要连接时请求设备恢复无线调试；控制结束后设备自动退出保活。继续注册？','注册此电脑','YesNo','Question') -eq 'Yes'){$w.Tag=$this.Tag;$w.Close()}
    });$panel.Children.Add($enroll)|Out-Null
   }
  }
 }
 $close=New-Object Windows.Controls.Button;$close.Content='关闭';$close.Padding='8';$close.IsCancel=$true;$close.Add_Click({[Windows.Window]::GetWindow($this).Close()});$panel.Children.Add($close)|Out-Null
 $dialog.Content=$panel;$script:assistantOpen=$true
 try{$null=$dialog.ShowDialog()}finally{$script:assistantOpen=$false}
 if($dialog.Tag){Start-Action ([string]$dialog.Tag) $transport $serial}
}
$Companion.Add_Click({
 $d=$Devices.SelectedItem;if(!$d -or $d.State -ne 'device' -or !$d.Serial){$Status.Text='请先连接并选择设备。';return}
 Start-Action companion-status $d.Transport $d.Serial
})
function Select-LegacyRuntime{
 $dlg=New-Object System.Windows.Forms.FolderBrowserDialog;$dlg.Description='高级：选择已有的连接组件目录（含 adb.exe 和 scrcpy.exe）'
 if($script:legacyDir -and (Test-Path -LiteralPath $script:legacyDir)){$dlg.SelectedPath=$script:legacyDir}
 if($dlg.ShowDialog() -eq 'OK'){
  if((Test-Path -LiteralPath (Join-Path $dlg.SelectedPath 'adb.exe')) -and (Test-Path -LiteralPath (Join-Path $dlg.SelectedPath 'scrcpy.exe'))){$settings.scrcpyDir=$dlg.SelectedPath;$script:legacyDir=$dlg.SelectedPath;$settings.legacyScrcpyDir=$dlg.SelectedPath;Save-Settings;Update-Location;Set-Busy $false;Start-Action scan}else{$Status.Text='所选目录不是完整连接组件。'}
 }
}
$Folder.Add_Click({
 $menu=New-Object Windows.Controls.ContextMenu
 foreach($x in @(@{Name='自动配置 / 修复连接组件';Action='repair'},@{Name='连接帮助';Action='help'},@{Name='检查更新';Action='update'},@{Name='高级：使用已有组件';Action='legacy'})){
  $item=New-Object Windows.Controls.MenuItem;$item.Header=$x.Name;$item.Tag=$x.Action
  $item.Add_Click({
   switch($this.Tag){
    'repair'{if(Test-ManagedRuntime $managed){$settings.scrcpyDir=$managed;Save-Settings;Update-Location;Set-Busy $false;Start-Action scan}else{Start-RuntimeSetup -Repair}}
    'help'{Start-Process (Join-Path $root 'README.md')}
    'update'{if($NoUpdate){$Status.Text='验收版暂不检查自动更新。'}else{$script:updateNext=[DateTime]::UtcNow;$Status.Text='正在检查更新…'}}
    'legacy'{Select-LegacyRuntime}
   }
  });$menu.Items.Add($item)|Out-Null
 }
 $menu.PlacementTarget=$Folder;$menu.IsOpen=$true
})
$Pair.Add_Click({$p=$Code.Password;$Code.Clear();Start-Action pair $Endpoint.Text.Trim() $p})
$Connect.Add_Click({Start-Action connect $Endpoint.Text.Trim()})
$Refresh.Add_Click({Start-Action scan})
$Auto.Add_Click({$settings.autoReconnect=[bool]$Auto.IsChecked;Save-Settings})
$Wake.Add_Click({$d=$Devices.SelectedItem;if(!$d -or $d.State -ne 'device' -or !$d.Serial){$Status.Text='请选择已连接的设备。';return};Start-Action wake $d.Transport $d.Serial})
$Forget.Add_Click({$d=$Devices.SelectedItem;if($d){$settings.devices=@($settings.devices|Where-Object Serial -ne $d.Serial);Save-Settings;Start-Action scan}})
function Open-Selected{
 $d=$Devices.SelectedItem;if($script:busy){return}
 if(!$d){$Status.Text='请选择设备。';return}
 if($d.State -ne 'device'){if($d.Serial -and @($settings.devices|Where-Object Serial -eq $d.Serial).Count){Start-Action wake-connect '' $d.Serial}else{$Status.Text='请先连接设备。'};return}
 try{
  $actual=@(Get-AndroidDevices (Get-AdbPath)|Where-Object {$_.Transport -eq $d.Transport -and $_.State -eq 'device'})
  if(!$actual.Count -or ($d.Serial -and $actual[0].Serial -ne $d.Serial)){throw '设备已断开或标识变化，请刷新。'}
  if($d.Transport -match '["\r\n]'){throw 'Invalid transport'}
  if(!$d.Serial -or $d.Serial -match '["\r\n]' -or $settings.scrcpyDir -match '["\r\n]'){throw '请刷新并选择具有设备标识的在线设备。'}
  $spec=Get-ScrcpyLaunchSpec (Join-Path $settings.scrcpyDir 'scrcpy.exe') $root $settings.keyboardMode
  $helper=Join-Path $root 'Scrcpy-Session.ps1'
  $args='-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "'+$helper+'" -ScrcpyDir "'+$settings.scrcpyDir.TrimEnd('\')+'" -Transport "'+$d.Transport+'" -Serial "'+$d.Serial+'" -KeyboardMode '+(Get-KeyboardMode $settings.keyboardMode)
  if($script:sessions.ContainsKey($d.Serial)){try{$script:sessions[$d.Serial].Refresh();if(!$script:sessions[$d.Serial].HasExited){$Status.Text='该设备控制窗口已打开。';return}}catch{};$script:sessions.Remove($d.Serial)}
  if($d.Kind -eq 'TLS' -and !$IntegrationTest -and $DataDir -notmatch '["\r\n]'){
   $args+=' -DataDir "'+$DataDir.TrimEnd('\')+'"'
   $pendingLease=Get-PendingControllerLease @($script:pendingLeases) $d.Serial
   if(!$pendingLease){try{$pendingLease=Get-StoredPendingControllerLease $DataDir $d.Serial}catch{}}
   if($pendingLease){$args+=' -PendingLeaseId '+$pendingLease.Session}
  }
  $script:sessions[$d.Serial]=Start-Process -FilePath 'powershell.exe' -WorkingDirectory $root -ArgumentList $args -PassThru
  $script:pendingLeases=@($script:pendingLeases|Where-Object Serial -ne $d.Serial)
  $settings.devices=@(Merge-RememberedAndroidDevice @($settings.devices) $actual[0]);Save-Settings
  $Status.Text='已启动控制窗口：'+$spec.Label+'。'
 }catch{$Status.Text=$_.Exception.Message}
}
$Open.Add_Click({Open-Selected});$Devices.Add_MouseDoubleClick({Open-Selected})
$Guide.Add_Click({Start-Process (Join-Path $root 'README.md')})
$timer=New-Object Windows.Threading.DispatcherTimer;$timer.Interval=[TimeSpan]::FromMilliseconds(350)
$timer.Add_Tick({
 if($script:assistantOpen){return}
 if($script:job -and $script:job.State -in @('Completed','Failed','Stopped')){
  $assistantState=$null;$assistantTransport='';$assistantSerial='';$openSerial=''
  try{
   $r=Receive-Job $script:job -ErrorAction Stop
   if($script:job.State -ne 'Completed'){throw '操作未完成。'}
   if($script:jobKind -eq 'runtime'){
    $path=[string]$r;if(!(Test-ManagedRuntime $path)){throw '连接组件完整性验证失败。'}
    $settings.scrcpyDir=$path;Save-Settings;Update-Location;$Status.Text='连接组件已就绪。可以配对或连接设备。'
   }else{
    foreach($lease in @($r.PendingLeases)){if($lease){$script:pendingLeases=@($script:pendingLeases|Where-Object Serial -ne $lease.Serial)+@($lease)}}
    if($r.Remembered){$settings.devices=@(Merge-RememberedAndroidDevice @($settings.devices) $r.Remembered);Save-Settings}
    Update-List @($r.Rows);$typed=$Endpoint.Text
    $Endpoint.ItemsSource=@($r.Services|Where-Object {$_.Type -in @('_adb-tls-connect._tcp','_adb-tls-pairing._tcp')}|Select-Object -ExpandProperty Address -Unique)
    $Endpoint.Text=$typed;$Status.Text=if($r.Message){$r.Message}else{'设备状态已更新'}
    $openSerial=[string]$r.OpenSerial;$assistantState=$r.Assistant;$assistantTransport=[string]$r.TargetTransport;$assistantSerial=[string]$r.TargetSerial
   }
  }catch{
   $Status.Text=$_.Exception.Message
   if($script:jobKind -eq 'runtime'){
    if($script:legacyDir -and (Test-Path -LiteralPath (Join-Path $script:legacyDir 'adb.exe')) -and (Test-Path -LiteralPath (Join-Path $script:legacyDir 'scrcpy.exe'))){
     $settings.scrcpyDir=$script:legacyDir;Update-Location;$Status.Text='官方组件下载未完成。已保留之前使用的连接组件，可在设置中重试。'
    }else{$Location.Text='连接组件尚未准备';$Status.Text='连接组件准备失败。可在设置中重试；'+$_.Exception.Message}
   }
  }finally{$scanDelay=if($script:jobKind -eq 'runtime'){0}else{12};Remove-Job $script:job -Force;$script:job=$null;$script:jobKind='';Set-Busy $false;$script:nextScan=[DateTime]::UtcNow.AddSeconds($scanDelay)}
  if($openSerial -and $Devices.SelectedItem -and $Devices.SelectedItem.Serial -eq $openSerial){Open-Selected}
  if($assistantState -and $assistantSerial){Show-CompanionDialog $assistantState $assistantTransport $assistantSerial}
 }
 if(!$script:busy -and !(Get-AdbPath) -and !$script:runtimeAttempted -and !$script:explicitRuntime -and !$SmokeTest -and !$IntegrationTest){Start-RuntimeSetup}
 elseif(!$script:busy -and (Get-AdbPath) -and [DateTime]::UtcNow -ge $script:nextScan){Start-Action scan}
})
$win.Add_Closed({$timer.Stop();if($script:job){Stop-Job $script:job -ErrorAction SilentlyContinue;Remove-Job $script:job -Force -ErrorAction SilentlyContinue}})
Update-Location;Set-Busy $false
if($script:settingsWarning){$Status.Text=$script:settingsWarning}
if($SmokeTest){Write-Output 'WPF XAML and event binding OK';return}
if($IntegrationTest){
 $script:integrationPassed=$false
 $watch=New-Object Windows.Threading.DispatcherTimer
 $watch.Interval=[TimeSpan]::FromMilliseconds(300)
 $deadline=[DateTime]::UtcNow.AddSeconds(25)
 $watch.Add_Tick({
  if($Devices.Items.Count -gt 0 -and !$script:busy){
   $online=@($Devices.Items|Where-Object {$_.State -eq 'device' -and $_.Serial -and $_.Android})
   if($online.Count -gt 0 -and @($online|Group-Object Serial|Where-Object Count -gt 1).Count -eq 0){
    $script:integrationPassed=$true
    Write-Output ('GUI online unique devices: '+$online.Count)
    $watch.Stop();$win.Close()
   }
  }
  if([DateTime]::UtcNow -gt $deadline){$watch.Stop();$win.Close()}
 })
 $watch.Start()
}
# Release checks use a separate job; the device scan timer remains independent.
$script:updateJob=$null
$script:updateSeen=''
$script:updateNext=[DateTime]::UtcNow.AddSeconds(10)
$script:pendingUpdate=$null
$updateTimer=New-Object Windows.Threading.DispatcherTimer
$updateTimer.Interval=[TimeSpan]::FromSeconds(3)
$updateTimer.Add_Tick({
 if($script:updateJob -and $script:updateJob.State -in @('Completed','Failed','Stopped')){
  try{
   $candidate=Receive-Job $script:updateJob -ErrorAction Stop
   if($candidate -and [version]$candidate -gt $appVersion -and $candidate -ne $script:updateSeen){$script:pendingUpdate=$candidate}
  }catch{}finally{Remove-Job $script:updateJob -Force;$script:updateJob=$null}
 }
 if(!$script:updateJob -and [DateTime]::UtcNow -ge $script:updateNext){
  $script:updateNext=[DateTime]::UtcNow.AddHours(6)
  $script:updateJob=Start-Job {
   $r=Invoke-RestMethod -Uri 'https://api.github.com/repos/rizetngan/android-wifi-control/releases/latest' -Headers @{'User-Agent'='AndroidWiFiControl'} -TimeoutSec 15
   if(!$r.draft -and !$r.prerelease -and $r.tag_name -match '^v\d+\.\d+\.\d+$' -and @($r.assets|Where-Object name -eq ('Android-WiFi-Control-'+$r.tag_name+'-Windows.exe')).Count -eq 1 -and @($r.assets|Where-Object name -eq 'SHA256SUMS.txt').Count -eq 1){$r.tag_name.Substring(1)}
  }
 }
 if($script:pendingUpdate -and !$script:busy -and !$script:assistantOpen -and !(Get-Process scrcpy -ErrorAction SilentlyContinue)){
  $v=$script:pendingUpdate;$script:pendingUpdate=$null;$script:updateSeen=$v
  $installer=Join-Path $root 'Update-AndroidControl.ps1'
  if([System.Windows.MessageBox]::Show($win,"发现新版本 $v。现在更新吗？设备记录与设置将保留。",'软件更新','YesNo','Information') -eq 'Yes'){
   if(!(Test-Path -LiteralPath $installer)){Start-Process ('https://github.com/rizetngan/android-wifi-control/releases/tag/v'+$v);return}
   $helper=Join-Path $env:TEMP ('AndroidControl-Update-'+[guid]::NewGuid().ToString('N')+'.ps1')
   Copy-Item -LiteralPath $installer -Destination $helper
   Start-Process powershell.exe -ArgumentList @('-NoProfile','-File',('"'+$helper+'"'),'-SuiteLauncher','-Version',$v,'-WaitForPid',$PID)
   $win.Close()
  }
 }
})
$win.Add_Closed({$updateTimer.Stop();if($script:updateJob){Remove-Job $script:updateJob -Force -ErrorAction SilentlyContinue}})
if(!$IntegrationTest -and !$NoUpdate){$updateTimer.Start()}
$timer.Start();$null=$win.ShowDialog()
if($IntegrationTest){if(!$script:integrationPassed){throw 'GUI integration failed'};Write-Output 'GUI refresh and dedup PASS'}
