#!/usr/bin/env python3
"""Build v2.2.0-updater-compatible migration archive, pinned to exact primary EXE."""
import argparse,base64,hashlib,re,subprocess,zipfile
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument('--legacy-repo',required=True,type=Path)
p.add_argument('--exe',required=True,type=Path)
p.add_argument('--sha256',required=True)
p.add_argument('--out',required=True,type=Path)
args=p.parse_args()
sha=lambda b:hashlib.sha256(b).hexdigest()
expected=args.sha256.lower()
if not re.fullmatch('[0-9a-f]{64}',expected):raise SystemExit('Invalid executable hash')
if args.exe.name!='Android-WiFi-Control-v3.0.0-Windows.exe':raise SystemExit('Wrong release executable name')
if sha(args.exe.read_bytes())!=expected:raise SystemExit('EXE SHA mismatch')
def old(n):return subprocess.check_output(['git','-C',str(args.legacy_repo),'show','v2.2.0:'+n])
original=old('Android-WiFi-Control.ps1')
# Keep the old app operational if second-stage downloading fails. A one-line
# adjustment disables its old auto-check loop only in the explicit fallback.
marker=b'if(!$IntegrationTest){$updateTimer.Start()}'
if original.count(marker)!=1:raise SystemExit('Unexpected legacy source')
fallback=original.replace(marker,b'# Migration fallback: update through the retained normal shortcut.')
template=Path(__file__).with_name('Android-WiFi-Control.ps1.in').read_text(encoding='utf-8-sig')
wrapper=template.replace('__EXE_SHA256__',expected).replace('__LEGACY_SHA256__',sha(fallback)).replace('__LEGACY_BASE64__',base64.b64encode(fallback).decode('ascii')).encode('utf-8-sig')
base=Path(__file__).resolve().parent.parent
payload={'Android-WiFi-Control.ps1':wrapper}
for n in ['AndroidControl.psm1','Install-AndroidShortcut.ps1','Start-AndroidControl.bat','Scrcpy-Session.ps1','LICENSE']:
 payload[n]=old(n)
# Also satisfy the already distributed 2.2.1 QA updater's extra-file requirement.
for n in ['scrcpy-server-ime-5.0.1.jar','SCRCPY-LICENSE.txt','SCRCPY-IME.patch','SCRCPY-IME-BUILD.md']:
 payload[n]=(base/n).read_bytes()
payload['README.md']=('''# 旧版更新迁移包（仅用于 2.2.x 自动更新）
本包由旧版更新流程使用。正常首次安装、手工升级，请直接选择正式发布的 Android-WiFi-Control-v3.0.0-Windows.exe。
旧版确认更新后，此迁移包仅获取官方同版本 EXE 并核验固定 SHA-256 和发布校验清单。已有设备、设置及旧组件保留。
若网络下载失败，可选择继续使用旧版，或重新打开原快捷方式重试。
原始 2.2.0 代码仍依 MPL-2.0 分发，scrcpy 修改组件及 Apache 许可随附。
''').encode('utf-8')
args.out.parent.mkdir(parents=True,exist_ok=True)
with zipfile.ZipFile(args.out,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
 for n,data in sorted(payload.items()):
  i=zipfile.ZipInfo(n,(1980,1,1,0,0,0));i.compress_type=zipfile.ZIP_DEFLATED;i.external_attr=0o100644<<16
  z.writestr(i,data,compresslevel=9)
print(args.out,sha(args.out.read_bytes()),'pinned EXE',expected,'fallback',sha(fallback))
