package com.rizetngan.androidwificontrol.companion;
import android.Manifest;
import android.content.*;
import android.content.pm.PackageManager;
import android.location.LocationManager;
import android.net.*;
import android.net.wifi.*;
import android.os.Build;
import android.provider.Settings;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Locale;
final class ConnectionState {
 static final String ADB_WIFI="adb_wifi_enabled";
 static final String PERMISSION="android.permission.WRITE_SECURE_SETTINGS";
 static SharedPreferences prefs(Context c){return c.getSharedPreferences("connection",Context.MODE_PRIVATE);}
 static boolean enabled(Context c){return prefs(c).getBoolean("enabled", false)&&prefs(c).getBoolean("on_demand_consent",false);}
 static boolean granted(Context c,String permission){return c.checkSelfPermission(permission)==PackageManager.PERMISSION_GRANTED;}
 static boolean adbOn(Context c){
  if(Build.VERSION.SDK_INT<30)return false;
  try{return Settings.Global.getInt(c.getContentResolver(),ADB_WIFI,0)==1;}catch(RuntimeException e){return false;}
 }
 static boolean locationOn(Context c){
  LocationManager lm=c.getSystemService(LocationManager.class);return lm!=null&&lm.isLocationEnabled();
 }
 static boolean notifications(Context c){return Build.VERSION.SDK_INT<33||granted(c,Manifest.permission.POST_NOTIFICATIONS);}
 static boolean authorized(Context c){
  return Build.VERSION.SDK_INT>=30&&granted(c,PERMISSION)&&granted(c,Manifest.permission.ACCESS_FINE_LOCATION)
   &&granted(c,Manifest.permission.ACCESS_BACKGROUND_LOCATION)&&notifications(c);
 }
 static final class NetworkIdentity{
  final String label,fingerprint;
  NetworkIdentity(String label,String fingerprint){this.label=label;this.fingerprint=fingerprint;}
 }
 static NetworkIdentity wifiIdentity(Context c,WifiInfo info){
  if(!granted(c,Manifest.permission.ACCESS_FINE_LOCATION)||!locationOn(c)||info==null)return null;
  try{
   String ssid=info.getSSID(),bssid=info.getBSSID();
   if(ssid==null||ssid.isEmpty()||ssid.equals(WifiManager.UNKNOWN_SSID)||bssid==null||!bssid.matches("(?i)([0-9a-f]{2}:){5}[0-9a-f]{2}")
    ||bssid.equals("02:00:00:00:00:00")||bssid.equals("00:00:00:00:00:00"))return null;
   if(ssid.startsWith("\"")&&ssid.endsWith("\"")&&ssid.length()>1)ssid=ssid.substring(1,ssid.length()-1);
   byte[] h=MessageDigest.getInstance("SHA-256").digest((ssid+"\n"+bssid.toLowerCase(Locale.ROOT)).getBytes(StandardCharsets.UTF_8));
   StringBuilder f=new StringBuilder();for(byte b:h)f.append(String.format(Locale.ROOT,"%02x",b&255));
   return new NetworkIdentity(ssid,f.toString());
  }catch(Exception e){return null;}
 }
 @SuppressWarnings("deprecation") static NetworkIdentity wifi(Context c){
  if(!granted(c,Manifest.permission.ACCESS_FINE_LOCATION)||!locationOn(c))return null;
  try{
   ConnectivityManager cm=c.getSystemService(ConnectivityManager.class);boolean found=false;
   for(Network n:cm.getAllNetworks()){NetworkCapabilities cap=cm.getNetworkCapabilities(n);if(cap!=null&&cap.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)){found=true;break;}}
   if(!found)return null;
   WifiManager wm=(WifiManager)c.getApplicationContext().getSystemService(Context.WIFI_SERVICE);WifiInfo info=wm.getConnectionInfo();
   if(info==null||info.getSupplicantState()!=SupplicantState.COMPLETED)return null;
   return wifiIdentity(c,info);
  }catch(Exception e){return null;}
 }
 static boolean trusted(Context c){NetworkIdentity id=wifi(c);return id!=null&&id.fingerprint.equals(prefs(c).getString("trusted",""));}
 static void start(Context c){start(c,false);}
 static void start(Context c,boolean boot){
  if(!enabled(c)||!authorized(c))return;
  try{c.startForegroundService(new Intent(c,ConnectionService.class).setAction(boot?ConnectionService.BOOT:null));}
  catch(RuntimeException e){report(c,"系统暂未允许后台恢复，打开助手后重试");}
 }
 static boolean trustCurrent(Context c,NetworkIdentity chosen){
  NetworkIdentity actual=wifi(c);
  if(actual==null||chosen==null||!actual.fingerprint.equals(chosen.fingerprint)||!authorized(c)||!adbOn(c))return false;
  if(!prefs(c).edit().putString("trusted",actual.fingerprint).putString("label",actual.label) .putBoolean("enabled",true).putBoolean("on_demand_consent",true).putBoolean("armed_idle_off",false).remove("controller_id").remove("controller_mod").remove("controller_exp").remove("replay_nonces").remove("controller_sessions").commit())return false;
  start(c);return true;
 }
 static boolean canRearm(Context c){return prefs(c).getBoolean("on_demand_consent",false)&&authorized(c)&&trusted(c)&&!prefs(c).getString("controller_id","").isEmpty();}
 static boolean rearm(Context c){
  if(!canRearm(c))return false;
  if(!prefs(c).edit().putBoolean("enabled",true).putBoolean("armed_idle_off",!adbOn(c)).commit())return false;
  start(c);return true;
 }
 static void pause(Context c){
  prefs(c).edit().putBoolean("enabled",false).putBoolean("armed_idle_off",false).commit();
  report(c,"无线调试手动关闭 · 按需连接已暂停");
  c.stopService(new Intent(c,ConnectionService.class));
 }
 static void stop(Context c){prefs(c).edit().putBoolean("enabled",false).putBoolean("armed_idle_off",false).remove("controller_id").remove("controller_mod").remove("controller_exp").remove("replay_nonces").remove("controller_sessions").commit();report(c,"已停止连接恢复");c.stopService(new Intent(c,ConnectionService.class));}
 static void report(Context c,String result){
  SharedPreferences p=prefs(c);if(result.equals(p.getString("result","")))return;
  String line=new java.text.SimpleDateFormat("MM-dd HH:mm:ss",Locale.getDefault()).format(new java.util.Date())+"  "+result;
  String[] previous=p.getString("history","").split("\n",-1);
  StringBuilder history=new StringBuilder(line);
  int added=1;for(String old:previous)if(!old.isEmpty()&&added++<16)history.append("\n").append(old);
  p.edit().putString("result",result).putString("history",history.toString()).apply();
 }
 static String history(Context c){String h=prefs(c).getString("history","");return h.isEmpty()?"暂无连接恢复记录":h;}

 static String diagnostic(Context c){
  if(Build.VERSION.SDK_INT<30)return "此系统不支持无线调试配对";
  if(!enabled(c))return adbOn(c)?"无线调试已开启 · 自动恢复未开启":"无线调试未开启";
  if(!authorized(c))return "恢复已暂停 · 缺少系统权限";
  if(!locationOn(c))return "恢复已暂停 · Wi-Fi 识别不可用";
  if(!trusted(c))return "等待已授权的 Wi-Fi";
  return prefs(c).getString("result",adbOn(c)?"可信 Wi-Fi · 无线调试已开启":"等待无线调试恢复");
 }
}
