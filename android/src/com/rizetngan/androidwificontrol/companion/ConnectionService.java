package com.rizetngan.androidwificontrol.companion;
import android.app.*;
import android.content.*;
import android.database.ContentObserver;
import android.net.*;
import android.net.wifi.*;
import android.os.*;
import android.provider.Settings;
import java.net.*;
import java.security.PublicKey;
import java.util.*;
import java.util.concurrent.atomic.AtomicBoolean;

public final class ConnectionService extends Service {
 static final String STOP="com.rizetngan.androidwificontrol.companion.STOP_CONNECTION";
 static final String BOOT="com.rizetngan.androidwificontrol.companion.BOOT";
 private static final int ID=1031;
 private static final String CHANNEL="connection_monitor";
 private final Handler handler=new Handler(Looper.getMainLooper());
 private final WakeLease lease=new WakeLease();
 private final Map<Network,NetworkCapabilities> networks=new LinkedHashMap<>();
 private final Map<Network,ConnectionState.NetworkIdentity> identities=new LinkedHashMap<>();
 private ConnectivityManager cm;private WifiManager wm;private PowerManager.WakeLock lock;
 private WifiCallback network;private boolean registered,observing,foreground;
 private Network trustedNetwork,listenerNetwork;
 private InetAddress listenerAddress;private int listenerPrefix;
 private String listenerController="";
 private DatagramSocket socket,broadcastSocket;private final AtomicBoolean incoming=new AtomicBoolean();
 private boolean ownAdb,seenOn,requested,networkLost,externalOnSeen,idleSawOn;
 private long idleOffSince=-1;
 private long requestAt,manualOffSince=-1;
 private String lastShown="";
 private final Runnable check=this::evaluate;
 private class WifiCallback extends ConnectivityManager.NetworkCallback{
  WifiCallback(){super();}
  WifiCallback(int flags){super(flags);}
  @Override public void onAvailable(Network n){networks.put(n,null);queue(1000);}
  @Override public void onLost(Network n){
   networks.remove(n);identities.remove(n);
   if(n.equals(trustedNetwork)){trustedNetwork=null;networkLost=true;manualOffSince=-1;idleOffSince=-1;idleSawOn=false;stopListener();}
   queue(600);
  }
  @Override public void onCapabilitiesChanged(Network n,NetworkCapabilities c){
   networks.put(n,c);
   if(Build.VERSION.SDK_INT>=31&&c.getTransportInfo() instanceof WifiInfo){
    ConnectionState.NetworkIdentity id=ConnectionState.wifiIdentity(ConnectionService.this,(WifiInfo)c.getTransportInfo());
    if(id!=null)identities.put(n,id);else identities.remove(n);
   }
   queue(1000);
  }
  @Override public void onLinkPropertiesChanged(Network n,LinkProperties p){queue(600);}
 }
 private final ContentObserver setting=new ContentObserver(handler){
  @Override public void onChange(boolean selfChange){
   // An off/on cycle observed on an unchanged network forfeits ownership.
   if(lease.exists()&&seenOn&&!ConnectionState.adbOn(ConnectionService.this)&&manualOffSince<0)manualOffSince=SystemClock.elapsedRealtime();
   queue(300);
  }
 };
 private void queue(long delay){
  long remain=lease.exists()?Math.max(0,lease.deadline()-SystemClock.elapsedRealtime()):Long.MAX_VALUE;
  handler.removeCallbacks(check);handler.postDelayed(check,Math.min(delay,remain));
 }
 @Override public void onCreate(){
  super.onCreate();
  getSystemService(NotificationManager.class).createNotificationChannel(new NotificationChannel(CHANNEL,"无线连接恢复",NotificationManager.IMPORTANCE_LOW));
  startForeground(ID,notification("正在核对可信 Wi-Fi"));foreground=true;
  cm=getSystemService(ConnectivityManager.class);wm=getApplicationContext().getSystemService(WifiManager.class);
  lock=getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK,"AndroidWiFiControl:ActiveConnection");
  lock.setReferenceCounted(false);
  try{
   network=Build.VERSION.SDK_INT>=31?new WifiCallback(ConnectivityManager.NetworkCallback.FLAG_INCLUDE_LOCATION_INFO):new WifiCallback();
   cm.registerNetworkCallback(new NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build(),network,handler);registered=true;
   getContentResolver().registerContentObserver(Settings.Global.getUriFor(ConnectionState.ADB_WIFI),false,setting);observing=true;
  }catch(RuntimeException e){ConnectionState.report(this,"系统未提供网络监听，自动恢复已停止");ConnectionState.stop(this);stopSelf();}
 }
 @Override public int onStartCommand(Intent i,int flags,int startId){
  if(i!=null&&STOP.equals(i.getAction())){ConnectionState.stop(this);endWork();stopSelf();return START_NOT_STICKY;}
  if(!ConnectionState.enabled(this)||!ConnectionState.authorized(this)){endWork();stopSelf();return START_NOT_STICKY;}
  queue(300);return START_NOT_STICKY;
 }
 private Notification notification(String summary){
  PendingIntent open=PendingIntent.getActivity(this,72,new Intent(this,MainActivity.class),PendingIntent.FLAG_IMMUTABLE|PendingIntent.FLAG_UPDATE_CURRENT);
  PendingIntent stop=PendingIntent.getService(this,73,new Intent(this,ConnectionService.class).setAction(STOP),PendingIntent.FLAG_IMMUTABLE|PendingIntent.FLAG_UPDATE_CURRENT);
  return new Notification.Builder(this,CHANNEL).setSmallIcon(android.R.drawable.ic_menu_share).setContentTitle("设备连接助手").setContentText(summary).setContentIntent(open).setOngoing(true).setOnlyAlertOnce(true).addAction(new Notification.Action.Builder(null,"停止恢复",stop).build()).build();
 }
 private void status(String msg){ConnectionState.report(this,msg);if(!msg.equals(lastShown)){lastShown=msg;getSystemService(NotificationManager.class).notify(ID,notification(msg));}}
 private Network trusted(){
  if(wm.getWifiState()!=WifiManager.WIFI_STATE_ENABLED||networks.size()!=1||!ConnectionState.locationOn(this))return null;
  Network n=networks.keySet().iterator().next();
  ConnectionState.NetworkIdentity id=identities.get(n);
  if(id==null)id=ConnectionState.wifi(this);
  if(id==null||!id.fingerprint.equals(ConnectionState.prefs(this).getString("trusted","")))return null;
  return n;
 }
 private LinkAddress address(Network n){
  LinkProperties p=cm.getLinkProperties(n);
  if(p==null)return null;
  LinkAddress result=null;
  for(LinkAddress a:p.getLinkAddresses()){
   InetAddress i=a.getAddress();
   if(i instanceof Inet4Address&&(i.isSiteLocalAddress()||i.isLinkLocalAddress())&&a.getPrefixLength()>=8&&a.getPrefixLength()<=30){
    if(result!=null)return null;result=a;
   }
  }return result;
 }
 private void stopListener(){
  DatagramSocket old=socket,broadcast=broadcastSocket;socket=null;broadcastSocket=null;listenerNetwork=null;listenerAddress=null;listenerController="";
  if(old!=null)old.close();if(broadcast!=null)broadcast.close();
 }
 private void refreshListener(Network n){
  SharedPreferences prefs=ConnectionState.prefs(this);
  String controller=prefs.getString("controller_id","");
  PublicKey key=WakeProtocol.key(prefs.getString("controller_mod",""),prefs.getString("controller_exp",""));
  LinkAddress address=n==null?null:address(n);
  if(address==null||key==null||!WakeProtocol.id(controller)){stopListener();return;}
  if(socket!=null&&n.equals(listenerNetwork)&&address.getAddress().equals(listenerAddress)&&address.getPrefixLength()==listenerPrefix&&controller.equals(listenerController))return;
  stopListener();
  try{
   DatagramSocket s=new DatagramSocket(null);
   try{n.bindSocket(s);s.bind(new InetSocketAddress(address.getAddress(),WakeProtocol.PORT));}
   catch(Exception e){s.close();throw e;}
   socket=s;listenerNetwork=n;listenerAddress=address.getAddress();listenerPrefix=address.getPrefixLength();listenerController=controller;
   InetAddress local=listenerAddress;int prefix=listenerPrefix;
   Thread thread=new Thread(()->listen(s,n,local,prefix,controller,key),"AWIC-LAN");thread.setDaemon(true);thread.start();
   // Broadcast is a best-effort discovery aid. Bind only this trusted
   // subnet broadcast address, never 0.0.0.0 or an Internet interface.
   InetAddress directed=WakeProtocol.directedBroadcast(local,prefix);
   if(directed!=null)try{
    DatagramSocket b=new DatagramSocket(null);
    try{n.bindSocket(b);b.setBroadcast(true);b.bind(new InetSocketAddress(directed,WakeProtocol.PORT));}
    catch(Exception e){b.close();throw e;}
    broadcastSocket=b;
    Thread bt=new Thread(()->listen(b,n,local,prefix,controller,key),"AWIC-LAN-discovery");bt.setDaemon(true);bt.start();
   }catch(Exception ignored){}
  }catch(Exception e){status("局域网监听暂不可用 · 请检查网络");}
 }
 private void listen(DatagramSocket s,Network n,InetAddress local,int prefix,String controller,PublicKey key){
  byte[] buffer=new byte[WakeProtocol.MAX_PACKET+1];long period=0;int checked=0;
  try{
   while(!s.isClosed()){
    DatagramPacket packet=new DatagramPacket(buffer,buffer.length);s.receive(packet);
    if(!WakeProtocol.localPeer(packet.getAddress(),local,prefix))continue;
    long now=SystemClock.elapsedRealtime();
    if(now-period>=1000){period=now;checked=0;}
    if(++checked>32)continue;
    WakeProtocol.Message m=WakeProtocol.verify(buffer,packet.getLength(),controller,key,System.currentTimeMillis());
    if(m!=null&&incoming.compareAndSet(false,true))handler.post(()->{
     try{if((socket==s||broadcastSocket==s)&&n.equals(trusted())&&controller.equals(ConnectionState.prefs(this).getString("controller_id",""))&&(s==socket||m.action.equals("WAKE")))receive(m);}
     finally{incoming.set(false);}
    });
   }
  }catch(Exception ignored){}
  finally{handler.post(()->{if(socket==s){stopListener();queue(3000);}else if(broadcastSocket==s){broadcastSocket=null;}});}
 }
 // Persist accepted nonce and every admitted session ID for the enrollment lifetime.
 // Refuse excess entries rather than silently evict replay protection.
 private boolean record(WakeProtocol.Message m,boolean newSession){
  SharedPreferences p=ConnectionState.prefs(this);
  long now=System.currentTimeMillis();
  if(m.issued<now-WakeProtocol.SKEW_MS||m.issued>now+WakeProtocol.SKEW_MS)return false;
  Set<String> previous=p.getStringSet("replay_nonces",Collections.emptySet());
  Set<String> next=new HashSet<>();
  for(String item:previous){
   try{int sep=item.indexOf(':');if(sep<0)continue;String nonce=item.substring(0,sep);long expiry=Long.parseLong(item.substring(sep+1));
    if(expiry>=now){if(nonce.equals(m.nonce))return false;next.add(item);}
   }catch(RuntimeException ignored){}
  }
  if(next.size()>=256)return false;
  next.add(m.nonce+":"+(m.issued+WakeProtocol.SKEW_MS));
  Set<String> sessions=new HashSet<>();
  for(String v:p.getStringSet("controller_sessions",Collections.emptySet())){
   try{int sep=v.indexOf(':');if(sep<0)continue;String id=v.substring(0,sep);long expiry=Long.parseLong(v.substring(sep+1));
    if(expiry>=now){if(id.equals(m.session)){if(newSession)return false;continue;}sessions.add(v);}
   }catch(RuntimeException ignored){}
  }
  if(sessions.size()>=4096)return false;
  sessions.add(m.session+":"+(now+WakeLease.TOMBSTONE_MS));
  return p.edit().putStringSet("replay_nonces",next).putStringSet("controller_sessions",sessions).commit();
 }
 private void receive(WakeProtocol.Message m){
  if(!ConnectionState.enabled(this)||!ConnectionState.authorized(this)||trusted()==null)return;
  long now=SystemClock.elapsedRealtime();
  if(lease.expire(now))finishOwnership();
  boolean wake=m.action.equals("WAKE");
  boolean duplicate=wake&&lease.active()&&m.session.equals(lease.session());
  boolean fresh=wake&&!duplicate;
  if(fresh&&!lease.exists()&&!ConnectionState.adbOn(this)){
   SharedPreferences p=ConnectionState.prefs(this);
   if(WakeLease.canArmAfterNetworkLoss(networkLost,true,false)){
    if(!p.edit().putBoolean("armed_idle_off",true).commit())return;
    networkLost=false;idleSawOn=false;idleOffSince=-1;
   }
   if(idleSawOn||!p.getBoolean("armed_idle_off",false))return;
  }
  if(fresh&&lease.active())return;
  if(!fresh&&(!lease.active()||!m.session.equals(lease.session())))return;
  if(!record(m,fresh)||!lease.accept(m,now))return;
  if(duplicate)return; // do not extend lease or reset ownership for WAKE retry
  if(fresh){
   boolean on=ConnectionState.adbOn(this);
   // Keep ownership across a signed new WAKE in the grace interval only
   // if no external toggle has been observed.
   seenOn=on;manualOffSince=-1;networkLost=false;requested=false;
   if(!ownAdb)externalOnSeen=on;
   ConnectionState.prefs(this).edit().putBoolean("armed_idle_off",false).commit();
  }
  if(m.action.equals("END"))status("电脑已断开 · 180 秒后释放连接保活");
  adjustLock();
  evaluate();
 }
 private void adjustLock(){
  boolean needed=lease.active()||(lease.grace()&&ownAdb);
  if(!needed){releaseLock();return;}
  // Bounded timeout is a failsafe; exact cleanup is usually performed by Handler.
  long remaining=Math.max(1,lease.deadline()-SystemClock.elapsedRealtime());
  try{lock.acquire(remaining+2000L);}catch(RuntimeException e){status("系统不允许连接保活");}
 }
 private void releaseLock(){try{if(lock!=null&&lock.isHeld())lock.release();}catch(RuntimeException ignored){}}
 private void finishOwnership(){
  // Never disable pre-existing/external ADB, or toggle after an unknown network or manual off/on cycle.
  if(ownAdb&&!externalOnSeen&&manualOffSince<0&&ConnectionState.adbOn(this)&&trusted()!=null){
   try{if(Settings.Global.putInt(getContentResolver(),ConnectionState.ADB_WIFI,0)){ConnectionState.prefs(this).edit().putBoolean("armed_idle_off",true).commit();idleSawOn=false;idleOffSince=-1;}}
   catch(RuntimeException e){status("系统未关闭助手开启的无线调试 · 请检查系统设置");}
  }
  ownAdb=false;seenOn=false;requested=false;networkLost=false;externalOnSeen=false;manualOffSince=-1;releaseLock();
 }
 private void endWork(){lease.cancel(SystemClock.elapsedRealtime());finishOwnership();stopListener();}
 private void evaluate(){
  if(!ConnectionState.enabled(this)||!ConnectionState.authorized(this)){endWork();status("连接恢复已停止 · 权限未满足");stopSelf();return;}
  long now=SystemClock.elapsedRealtime();
  if(lease.expire(now)){finishOwnership();status("连接已释放 · 等待电脑连接");}
  Network current=trusted();
  boolean radioOff=wm.getWifiState()!=WifiManager.WIFI_STATE_ENABLED;
  if(trustedNetwork!=null&&!trustedNetwork.equals(current)){if(radioOff||!networks.containsKey(trustedNetwork)||current!=null)networkLost=true;}
  if(current!=null)trustedNetwork=current;
  refreshListener(current);
  if(current==null){
   // Unknown identity may be temporary. No write and no socket; a verified
   // different Wi-Fi must cancel the lease to avoid roaming authorization.
   ConnectionState.NetworkIdentity id=ConnectionState.wifi(this);
   if(id!=null&&!id.fingerprint.equals(ConnectionState.prefs(this).getString("trusted",""))){lease.cancel(SystemClock.elapsedRealtime());ownAdb=false;releaseLock();}
   if(radioOff||networkLost){manualOffSince=-1;requested=false;seenOn=false;idleSawOn=false;idleOffSince=-1;}
   status("等待已授权的 Wi-Fi");queue(15000);return;
  }
  if(!lease.exists()){
   boolean adbOn=ConnectionState.adbOn(this);
   SharedPreferences p=ConnectionState.prefs(this);
   boolean enrolled=!p.getString("controller_id","").isEmpty();
   if(adbOn){idleSawOn=true;idleOffSince=-1;networkLost=false;if(p.getBoolean("armed_idle_off",false))p.edit().putBoolean("armed_idle_off",false).commit();}
   else if(enrolled&&WakeLease.canArmAfterNetworkLoss(networkLost,true,false)){
    // We have positively observed loss of the same trusted Wi-Fi transport,
    // followed by a verified trusted reconnection. Do not enable ADB here;
    // only permit the enrolled controller's later signed WAKE.
    p.edit().putBoolean("armed_idle_off",true).commit();networkLost=false;idleSawOn=false;idleOffSince=-1;
   }
   else if(enrolled&&(idleSawOn||!p.getBoolean("armed_idle_off",false))){
    if(idleOffSince<0)idleOffSince=now;
    if(now-idleOffSince<6500L){status("正在确认无线调试关闭原因");queue(1500);return;}
    ConnectionState.pause(this);stopSelf();return;
   }
   status(ConnectionState.prefs(this).getString("controller_id","").isEmpty()?"可信 Wi-Fi · 请从电脑端授权连接恢复":"可信 Wi-Fi · 等待电脑连接");
   // No lock or repeated polling needed in the ordinary idle state;
   // callbacks and low-frequency permission/identity fallback remain available.
   queue(30000);return;
  }
  boolean on=ConnectionState.adbOn(this);
  if(lease.grace()){
   if(!on){ownAdb=false;if(manualOffSince>=0)externalOnSeen=true;adjustLock();}
   if(on&&manualOffSince>=0){ownAdb=false;externalOnSeen=true;adjustLock();}
   status("电脑已断开 · 等待释放连接保活");queue(30000);return;
  }
  if(on){
   if(manualOffSince>=0&&!networkLost){ownAdb=false;externalOnSeen=true;}
   if(!seenOn&&!requested)externalOnSeen=true;
   seenOn=true;networkLost=false;manualOffSince=-1;
   status("电脑连接保活中 · 无线调试已开启");queue(30000);return;
  }
  if(networkLost){requested=false;seenOn=false;manualOffSince=-1;networkLost=false;}
  if(seenOn){
   if(manualOffSince<0)manualOffSince=now;
   if(now-manualOffSince<6500L){status("正在确认无线调试关闭原因");queue(1500);return;}
   ownAdb=false;lease.cancel(SystemClock.elapsedRealtime());releaseLock();status("无线调试已手动关闭 · 自动恢复停止");ConnectionState.pause(this);stopSelf();return;
  }
  if(!requested){
   requested=true;requestAt=now;
   try{
    boolean ok=Settings.Global.putInt(getContentResolver(),ConnectionState.ADB_WIFI,1);
    ownAdb=ok&&!externalOnSeen;
    status(ok?"已请求恢复无线调试 · 等待系统确认":"系统拒绝恢复无线调试 · 请手动开启");
   }catch(RuntimeException e){status("系统拒绝恢复无线调试 · 请手动开启");}
   queue(3500);return;
  }
  if(now-requestAt>=10000L){
   ownAdb=false;lease.cancel(SystemClock.elapsedRealtime());releaseLock();status("系统未确认恢复 · 请手动打开无线调试");queue(30000);return;
  }
  queue(2500);
 }
 @Override public void onDestroy(){
  handler.removeCallbacksAndMessages(null);endWork();
  if(registered)try{cm.unregisterNetworkCallback(network);}catch(RuntimeException ignored){}
  if(observing)try{getContentResolver().unregisterContentObserver(setting);}catch(RuntimeException ignored){}
  if(foreground)stopForeground(STOP_FOREGROUND_REMOVE);super.onDestroy();
 }
 @Override public IBinder onBind(Intent i){return null;}
}
