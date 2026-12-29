"""Offline integrity checks for the launchers, widgets and matching intent URLs."""
from pathlib import Path
import re, plistlib, json, xml.etree.ElementTree as ET
from hashlib import sha256

paths=['servis-ac','fis-cek','teklif-ac']
d=Path('staging')
check=lambda p: (Path(p).read_text(encoding='utf8'))
m=json.loads(check(d/'manifest.json'))
assert [i['url'] for i in m['shortcuts']]==['./'+p+'.html' for p in paths]
for p in paths:
    entry=check(d/(p+'.html'))
    launch=json.loads(check(d/(p+'.json')))
    assert launch['id']==launch['start_url']=='./'+p+'.html'
    assert (p+'.json') in entry and ('fis-kamera.js' in entry)==(p=='fis-cek')
    for icon in launch['icons']:
        data=(d/icon['src']).read_bytes()
        assert data.startswith(b'\x89PNG') and int.from_bytes(data[16:20],'big')==int(icon['sizes'].split('x')[0])
    for src in ['android/FieldWidget.java','ios/FieldAction.swift']:
        assert '"'+p+'"' in check(src)
print('OK: three matching routes, shortcut manifests and icons')
attr='{http://schemas.android.com/apk/res/android}'
app=ET.parse('android/AndroidManifest.xml')
assert not app.findall('uses-permission')
assert app.find('application/receiver').get(attr+'exported')=='false'
widget=ET.parse('android/res/layout/field.xml').getroot()
assert len(widget)==3 and widget.get(attr+'orientation')=='horizontal'
assert [n.get(attr+'id').split('/')[-1] for n in widget]==['visit','photo','quote']
print('OK: Android horizontal 3-widget controls, no application permissions')
ios=Path('ios')
host,ext=[plistlib.loads((ios/file).read_bytes()) for file in ['App.plist','Widget.plist']]
assert host['CFBundleURLTypes'][0]['CFBundleURLSchemes']==['gudesaha']
assert ext['NSExtension']['NSExtensionPointIdentifier']=='com.apple.widgetkit-extension'
p=check(ios/'GudeSaha.xcodeproj/project.pbxproj')
ids=re.findall(r'\b[B0-9A-F]{24}(?= = \{)',p)
assert len(ids)==len(set(ids)) and set(ids)==set(re.findall(r'\b[A-F0-9]{24}\b',p))
assert p.count('isa = PBXNativeTarget;')==2 and 'dstSubfolderSpec = 13;' in p
for f in ['FieldAction.swift','GudeSahaApp.swift','SahaWidget.swift','Assets.xcassets','Widget.plist','App.plist']:
    assert (ios/f).exists() and f in p
assert 'systemMedium' in check(ios/'SahaWidget.swift')
assert (ios/'Assets.xcassets/AppIcon.appiconset/AppIcon.png').read_bytes()[16:24]==bytes.fromhex('0000040000000400')
print('OK: iOS host and extension project references, plist, icon, scheme. Xcode build still required.')
print('web',sha256((d/'main.dart.js').read_bytes()).hexdigest())
