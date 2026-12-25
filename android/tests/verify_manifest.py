from pathlib import Path
import xml.etree.ElementTree as ET
base=Path(__file__).resolve().parents[1];ns='{http://schemas.android.com/apk/res/android}'
r=ET.parse(base/'AndroidManifest.xml').getroot()
assert r.get('package')=='com.rizetngan.androidwificontrol.companion'
assert r.get(ns+'versionName')=='3.0.0'
assert r.get(ns+'versionCode')=='300'
app=r.find('application')
for component in ('activity','receiver','service'):
 for entry in app.findall(component):
  if entry.get(ns+'name','').endswith('MainActivity'): continue
  if entry.get(ns+'name','').endswith('ControllerReceiver'):
   assert entry.get(ns+'exported')=='true' and entry.get(ns+'permission')=='android.permission.DUMP';continue
  assert entry.get(ns+'exported')=='false',entry.attrib
m=(base/'AndroidManifest.xml').read_text()
for forbidden in ('SCHEDULE_EXACT_ALARM','SYSTEM_ALERT_WINDOW','BIND_ACCESSIBILITY_SERVICE','PageNavigation','FireReceiver','FireActivity'):
 assert forbidden not in m,forbidden
src=base/'src/com/rizetngan/androidwificontrol/companion'
assert 'getBoolean("enabled", false)' in (src/'ConnectionState.java').read_text()
assert 'getBoolean("on_demand_consent",false)' in (src/'ConnectionState.java').read_text()
assert sorted(p.name for p in src.glob('*.java'))==['AppUpdates.java','ConnectionService.java','ConnectionState.java','ControllerReceiver.java','MainActivity.java','RestoreReceiver.java','WakeLease.java','WakeProtocol.java']
for file in src.glob('*.java'):
 for forbidden in ('com.alibaba.android.rimet','tcpip:5555','com.termux','Alarms.','Planner.','PageNavigation'):
  assert forbidden not in file.read_text(),(file,forbidden)
print('PASS manifest, non-exported monitor, opt-in off, no scheduler/accessibility or legacy dependencies')
