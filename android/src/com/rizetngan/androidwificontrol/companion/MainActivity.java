package com.rizetngan.androidwificontrol.companion;
import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.widget.*;
import android.graphics.Typeface;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.Manifest;

public final class MainActivity extends Activity {
    LinearLayout panel, stack;
    private TextView updateStatus;
    private Button checkUpdateButton, getUpdateButton;
    private boolean updateChecking;
    private String installedVersion = "";
    private TextView connectionStatus;
    private boolean renderedEnabled;
    private final android.os.Handler statusHandler=new android.os.Handler(android.os.Looper.getMainLooper());
    private final Runnable refreshConnection=new Runnable(){public void run(){
        if(renderedEnabled!=ConnectionState.enabled(MainActivity.this))render();
        else if(connectionStatus!=null)connectionStatus.setText(ConnectionState.diagnostic(MainActivity.this));
        statusHandler.postDelayed(this,2500);
    }};
    @Override public void onCreate(Bundle state){
        super.onCreate(state);
        try{installedVersion=getPackageManager().getPackageInfo(getPackageName(),0).versionName;}
        catch(android.content.pm.PackageManager.NameNotFoundException ignored){}
    }
    @Override public void onResume(){
        super.onResume();
        if(ConnectionState.enabled(this)&&ConnectionState.authorized(this))ConnectionState.start(this);
        render();statusHandler.removeCallbacks(refreshConnection);statusHandler.post(refreshConnection);
    }
    @Override public void onPause(){statusHandler.removeCallbacks(refreshConnection);super.onPause();}
    @Override public void onRequestPermissionsResult(int code,String[] permissions,int[] results){super.onRequestPermissionsResult(code,permissions,results);render();}
    int dp(float n){return Math.round(n*getResources().getDisplayMetrics().density);}
    private GradientDrawable background(int color,int radius,int stroke){
        GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(radius));
        if(stroke!=0)d.setStroke(dp(1),stroke);return d;
    }
    private final int ink=Color.rgb(27,37,50), muted=Color.rgb(96,110,127), accent=Color.rgb(38,89,180);
    void label(String s,int size){
        TextView v=new TextView(this);v.setText(s);v.setTextSize(size);
        v.setTextColor(size>=18?ink:muted);v.setPadding(0,dp(4),0,dp(9));
        if(size>=18)v.setTypeface(null,Typeface.BOLD);panel.addView(v);
    }
    LinearLayout card(){
        LinearLayout v=new LinearLayout(this);v.setOrientation(1);v.setPadding(dp(16),dp(14),dp(16),dp(12));
        v.setBackground(background(Color.WHITE,12,Color.rgb(224,230,238)));
        LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(-1,-2);lp.bottomMargin=dp(12);
        stack.addView(v,lp);panel=v;return v;
    }
    Button makeButton(String s){
        Button b=new Button(this);b.setAllCaps(false);b.setText(s);b.setTextSize(15);b.setTextColor(accent);
        b.setPadding(dp(13),dp(9),dp(13),dp(9));b.setMinHeight(dp(46));
        b.setBackground(background(Color.rgb(239,244,252),9,0));return b;
    }
    void button(String label,Runnable run){
        Button v=makeButton(label);v.setOnClickListener(w->{try{run.run();}
            catch(RuntimeException e){Toast.makeText(this,e instanceof IllegalArgumentException?e.getMessage():"操作未完成，请检查权限",Toast.LENGTH_LONG).show();}render();});
        LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(-1,-2);lp.topMargin=dp(6);panel.addView(v,lp);
    }
    void rowButtons(String left,Runnable l,String right,Runnable r){
        LinearLayout row=new LinearLayout(this);row.setOrientation(0);
        Button a=makeButton(left),b=makeButton(right);
        a.setOnClickListener(v->l.run());b.setOnClickListener(v->r.run());
        LinearLayout.LayoutParams ap=new LinearLayout.LayoutParams(0,-2,1);ap.rightMargin=dp(7);
        row.addView(a,ap);row.addView(b,new LinearLayout.LayoutParams(0,-2,1));panel.addView(row);
    }
    void openSettings(String action,boolean app){
        try{Intent i=new Intent(action);if(app)i.setData(Uri.parse("package:"+getPackageName()));startActivity(i);}
        catch(ActivityNotFoundException e){Toast.makeText(this,"请在系统设置中查找该项",Toast.LENGTH_LONG).show();}
    }
    void render(){
        renderedEnabled=ConnectionState.enabled(this);
        ScrollView scroll=new ScrollView(this);scroll.setBackgroundColor(Color.rgb(244,247,250));
        stack=new LinearLayout(this);stack.setOrientation(1);stack.setPadding(dp(20),dp(18),dp(20),dp(20));
        scroll.addView(stack);setContentView(scroll);panel=stack;
        label("Android WiFi Control",26);label("无线连接助手",16);
        card();drawConnection();
        card();label("连接诊断",19);
        label("局域网按需连接，结束后 180 秒释放保活；深度休眠下可能需先唤醒设备。",14);
        button("查看运行记录",()->new AlertDialog.Builder(this).setTitle("运行记录")
            .setMessage(ConnectionState.history(this)).setPositiveButton("关闭",null).show());
        card();appendUpdates();
    }
    void drawConnection(){
        label("无线连接",19);
        connectionStatus=new TextView(this);connectionStatus.setTextSize(16);connectionStatus.setTextColor(ink);
        connectionStatus.setPadding(0,dp(4),0,dp(9));connectionStatus.setText(ConnectionState.diagnostic(this));panel.addView(connectionStatus);
        if(Build.VERSION.SDK_INT<30){label("Android 11 起支持无线配对，可改用 USB 连接。",14);return;}
        if(ConnectionState.enabled(this)){
            label("已授权 Wi-Fi："+ConnectionState.prefs(this).getString("label",""),14);
            if(!ConnectionState.authorized(this))button("检查缺失权限",this::setupConnection);
            else if(!ConnectionState.locationOn(this))button("开启定位以识别 Wi-Fi",()->openSettings(Settings.ACTION_LOCATION_SOURCE_SETTINGS,false));
            else if(!ConnectionState.adbOn(this)&&ConnectionState.trusted(this)&&ConnectionState.prefs(this).getString("controller_id","").isEmpty())button("打开系统无线调试",()->openSettings(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS,false));
            else if(!ConnectionState.trusted(this))button("选择 Wi-Fi",()->openSettings(Settings.ACTION_WIFI_SETTINGS,false));
            button("停止自动恢复",()->ConnectionState.stop(this));
         }else if(ConnectionState.canRearm(this)){
            label("按需连接已暂停。重新授权后，电脑可在可信 Wi-Fi 请求连接。",14);
            button("重新授权按需连接",()->new AlertDialog.Builder(this).setTitle("恢复按需连接")
                .setMessage("允许已授权电脑在此 Wi-Fi 请求开启无线调试。助手只关闭自己开启的无线调试。")
                .setNegativeButton("取消",null).setPositiveButton("授权",(d,i)->{if(!ConnectionState.rearm(this))Toast.makeText(this,"网络或权限已改变，请重试",Toast.LENGTH_LONG).show();render();}).show());
        }else if(!ConnectionState.adbOn(this)){
            label("开启无线调试，再在电脑端使用配对码连接。",14);
            button("打开系统无线调试",()->openSettings(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS,false));
        }else{
            label("电脑端可配对。只响应已授权电脑在可信 Wi-Fi 内的连接请求。",14);
            button("系统配对入口",()->openSettings(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS,false));
            button("授权按需连接",this::setupConnection);
        }
    }
    void setupConnection(){
        if(Build.VERSION.SDK_INT<30)return;
        if(!ConnectionState.adbOn(this)){openSettings(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS,false);return;}
        if(!ConnectionState.granted(this,ConnectionState.PERMISSION)){
            new AlertDialog.Builder(this).setTitle("电脑端授权").setMessage("在电脑软件中选择本设备，点击「授权连接恢复」。这是安卓系统保护的权限，只需在已配对的设备上授权一次。").setPositiveButton("知道了",null).show();return;
        }
        if(!ConnectionState.granted(this,Manifest.permission.ACCESS_FINE_LOCATION)){
            new AlertDialog.Builder(this).setTitle("识别可信 Wi-Fi").setMessage("安卓需要精确位置权限才能读取当前 Wi-Fi 标识。助手只用于识别你授权的网络，不定位、不上传。").setNegativeButton("取消",null)
                .setPositiveButton("授权",(d,i)->requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION},111)).show();return;
        }
        if(!ConnectionState.locationOn(this)){openSettings(Settings.ACTION_LOCATION_SOURCE_SETTINGS,false);return;}
        if(!ConnectionState.granted(this,Manifest.permission.ACCESS_BACKGROUND_LOCATION)){
            new AlertDialog.Builder(this).setTitle("息屏后识别 Wi-Fi").setMessage("如需后台自动恢复，请在应用权限 → 位置信息选择「始终允许」。不需要保活时，可停止自动恢复并撤销权限。").setNegativeButton("取消",null)
                .setPositiveButton("打开应用权限",(d,i)->openSettings(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,true)).show();return;
        }
        if(Build.VERSION.SDK_INT>=33&&!ConnectionState.notifications(this)){requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS},112);return;}
        ConnectionState.NetworkIdentity wifi=ConnectionState.wifi(this);
        if(wifi==null){openSettings(Settings.ACTION_WIFI_SETTINGS,false);return;}
        new AlertDialog.Builder(this).setTitle("授权当前 Wi-Fi")
            .setMessage("网络："+wifi.label+"\n仅接受配对电脑的签名局域网连接请求，运行期间保持连接，结束后 180 秒释放助手开启的无线调试。待机无常驻 CPU 保活，深度休眠可能需要先唤醒。系统授权和配对仍由你确认。")
            .setNegativeButton("取消",null).setPositiveButton("授权按需连接",(d,i)->{if(!ConnectionState.trustCurrent(this,wifi))Toast.makeText(this,"Wi-Fi 或权限已改变，请重试",Toast.LENGTH_LONG).show();render();}).show();
    }
    private SharedPreferences updatePrefs(){return getSharedPreferences("release_check", MODE_PRIVATE);}
    private void appendUpdates(){
        label("应用版本 · "+installedVersion,16);
        updateStatus=new TextView(this);
        updateStatus.setTextSize(14);
        updateStatus.setAccessibilityLiveRegion(android.view.View.ACCESSIBILITY_LIVE_REGION_POLITE);
        panel.addView(updateStatus);
        checkUpdateButton=makeButton("检查更新");
        checkUpdateButton.setOnClickListener(v->checkUpdates(true));
        panel.addView(checkUpdateButton);
        getUpdateButton=makeButton("");
        getUpdateButton.setOnClickListener(v->openUpdate());
        panel.addView(getUpdateButton);
        drawUpdateStatus();
    }
    private void drawUpdateStatus(){
        if(updateStatus==null||isDestroyed())return;
        SharedPreferences prefs=updatePrefs();
        boolean checked=prefs.getLong("last",0)>0,ok=prefs.getBoolean("ok",false);
        String version=prefs.getString("version","");
        boolean available=ok&&AppUpdates.apkUrl(version,installedVersion)!=null;
        updateStatus.setText(updateChecking?"正在检查…":available?"有新版可下载":checked?(ok?"已是最新版":"未能检查更新，可稍后重试"):"点击检查 GitHub 正式安卓版。");
        checkUpdateButton.setEnabled(!updateChecking);
        getUpdateButton.setText(available?"下载 v"+version:"");
        getUpdateButton.setVisibility(available&&!updateChecking?android.view.View.VISIBLE:android.view.View.GONE);
    }
    private void checkUpdates(boolean force){
        if(updateChecking||isDestroyed())return;
        SharedPreferences prefs=updatePrefs();
        if(!force&&!AppUpdates.shouldCheck(System.currentTimeMillis(),prefs.getLong("last",0),prefs.getBoolean("ok",false)))return;
        updateChecking=true;
        drawUpdateStatus();
        new Thread(()->{
            String version="";
            boolean ok=false;
            try{version=AppUpdates.check(installedVersion);ok=true;}catch(Exception ignored){}
            prefs.edit().putLong("last",System.currentTimeMillis()).putBoolean("ok",ok).putString("version",version).apply();
            runOnUiThread(()->{updateChecking=false;drawUpdateStatus();});
        },"release-check").start();
    }
    private void openUpdate(){
        String url=AppUpdates.apkUrl(updatePrefs().getString("version",""),installedVersion);
        if(url==null)return;
        try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE));}
        catch(ActivityNotFoundException e){
            Toast.makeText(this,"未找到浏览器。请从应用的 GitHub Releases 下载。",Toast.LENGTH_LONG).show();
        }
    }
}
