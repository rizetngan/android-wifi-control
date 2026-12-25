#!/usr/bin/env python3
"""Create deterministic launcher resource from verified, explicitly provided Android companion."""
from pathlib import Path
import argparse, hashlib, zipfile, re
base = Path(__file__).resolve().parent.parent
name='android-wifi-control-companion-3.0.0.apk'
files=['Android-WiFi-Control.ps1','AndroidControl.psm1','Runtime.psm1','Controller.psm1','runtime-manifest.json','Scrcpy-Session.ps1','Install-AndroidShortcut.ps1','Start-AndroidControl.bat','Update-AndroidControl.ps1','SCRCPY-LICENSE.txt','SCRCPY-IME-BUILD.md','SCRCPY-IME.patch','scrcpy-server-ime-5.0.1.jar','LICENSE','THIRD_PARTY_NOTICES.md','README.md','README.en.md']
def sha(data):return hashlib.sha256(data).hexdigest()
parser=argparse.ArgumentParser()
parser.add_argument('--apk', required=True, type=Path)
parser.add_argument('--sha256', required=True, help='Exact SHA-256 from Android build verification')
arg=parser.parse_args()
expected=arg.sha256.lower()
assert re.fullmatch('[0-9a-f]{64}',expected)
assert arg.apk.name==name, arg.apk
data=arg.apk.read_bytes()
assert sha(data)==expected,'APK SHA mismatch'
with zipfile.ZipFile(arg.apk) as z:
    assert 'AndroidManifest.xml' in z.namelist() and 'classes.dex' in z.namelist()
assert sha((base/'scrcpy-server-ime-5.0.1.jar').read_bytes())=='180f21eb27a8e8f65db1ad76081bc5ee780b1659f19db2cfe78301f8d6cf025c'
payload={n:(base/n).read_bytes() for n in files}
payload[name]=data
payload[name+'.sha256']=(expected+'  '+name+'\n').encode('ascii')
out=base/'launcher'/'payload.zip'
with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
    for n,raw in sorted(payload.items()):
        i=zipfile.ZipInfo(n,(1980,1,1,0,0,0));i.compress_type=zipfile.ZIP_DEFLATED;i.external_attr=0o100644<<16
        z.writestr(i,raw,compresslevel=9)
print(out,sha(out.read_bytes()))
