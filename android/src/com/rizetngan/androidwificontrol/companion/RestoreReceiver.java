package com.rizetngan.androidwificontrol.companion;
import android.content.*;
public final class RestoreReceiver extends BroadcastReceiver{
 @Override public void onReceive(Context c,Intent i){
  if(Intent.ACTION_BOOT_COMPLETED.equals(i.getAction()))ConnectionState.start(c,true);
  else if(Intent.ACTION_MY_PACKAGE_REPLACED.equals(i.getAction()))ConnectionState.start(c);
 }
}
