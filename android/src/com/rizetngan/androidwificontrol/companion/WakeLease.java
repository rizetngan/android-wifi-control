package com.rizetngan.androidwificontrol.companion;
import java.util.*;
final class WakeLease {
 static final long WINDOW_MS=180000L;
 static boolean canArmAfterNetworkLoss(boolean confirmedLoss,boolean sameTrusted,boolean adbOn){return confirmedLoss&&sameTrusted&&!adbOn;}
 private String session;
 private boolean ended;
 private long deadline;
 private final LinkedHashMap<String,Long> closed=new LinkedHashMap<>();
 static final long TOMBSTONE_MS=600000L;
 String session(){return session;}
 boolean active(){return session!=null&&!ended;}
 boolean grace(){return session!=null&&ended;}
 boolean exists(){return session!=null;}
 long deadline(){return deadline;}
 private void retire(long now){
  if(session!=null)closed.put(session,now+TOMBSTONE_MS);
  session=null;ended=false;deadline=0;
 }
 boolean expire(long now){closed.entrySet().removeIf(e->e.getValue()<=now);if(session!=null&&now>=deadline){retire(now);return true;}return false;}
 void cancel(long now){retire(now);}
 boolean accept(WakeProtocol.Message m,long now){
  expire(now);
  if(closed.containsKey(m.session))return false;
  // Avoid unlimited session state; reject rather than evict closed IDs during this service life.
  if(closed.size()>=4096&&session==null)return false;
  if(m.action.equals("WAKE")){
   if(session!=null&&!ended)return session.equals(m.session);
   if(session!=null){if(session.equals(m.session)||closed.size()>=4096)return false;retire(now);}
   session=m.session;ended=false;deadline=now+WINDOW_MS;return true;
  }
  if(!m.session.equals(session)||ended)return false;
  if(m.action.equals("RENEW")){deadline=now+WINDOW_MS;return true;}
  if(m.action.equals("END")){ended=true;deadline=now+WINDOW_MS;return true;}
  return false;
 }
}
