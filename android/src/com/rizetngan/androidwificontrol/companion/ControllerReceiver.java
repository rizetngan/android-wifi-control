package com.rizetngan.androidwificontrol.companion;
import android.content.*;
public final class ControllerReceiver extends BroadcastReceiver {
 public static final String ENROLL="com.rizetngan.androidwificontrol.companion.ENROLL_CONTROLLER";
 @Override public void onReceive(Context c,Intent i){
  setResultCode(0);
  setResultData("AWIC_REJECTED");
  if(!ENROLL.equals(i.getAction())||!ConnectionState.enabled(c)||!ConnectionState.authorized(c)||!ConnectionState.trusted(c)||!ConnectionState.adbOn(c))return;
  String dev=i.getStringExtra("device_id"),mod=i.getStringExtra("modulus"),exp=i.getStringExtra("exponent");
  if(!WakeProtocol.id(dev)||WakeProtocol.key(mod,exp)==null)return;
  SharedPreferences p=ConnectionState.prefs(c);
  if(!p.getString("controller_id","").isEmpty()&&(!dev.equals(p.getString("controller_id",""))||!mod.equals(p.getString("controller_mod",""))||!exp.equals(p.getString("controller_exp",""))))return;
  boolean wasEnrolled=!p.getString("controller_id","").isEmpty();
  if(!p.edit().putString("controller_id",dev).putString("controller_mod",mod).putString("controller_exp",exp).commit())return;
  if(!wasEnrolled)ConnectionState.report(c,"电脑端已授权 · 等待连接");
  ConnectionState.start(c);
  setResultCode(1);setResultData("AWIC_ENROLLED");
 }
}
