#!/bin/bash
# Метаданные и ресурсы. Аргумент — каталог сборки scripts/dev.sh, без запуска приложений.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - "$@" <<'PY'
import hashlib, json, plistlib, shutil, subprocess, sys, tempfile
from pathlib import Path

def info(p):
    return plistlib.loads(p.read_bytes())

def digest(p):
    return hashlib.sha256(p.read_bytes()).digest()

def check_bundle(app, src, display, fingerprint):
    c=app/'Contents'
    actual=info(c/'Info.plist')
    for field in ('CFBundleExecutable','CFBundleIdentifier','NSServices','UtilitumusSecurityEpoch'):
        assert actual.get(field)==src.get(field),(app,field)
    assert (c/'MacOS'/app.stem).is_file()
    assert actual['CFBundleName']==('Speak' if app.stem=='Speak' else display),app
    assert actual['CFBundleDisplayName']==app.stem,app
    assert actual['CFBundleIconFile']=='AppIcon'
    assert digest(c/'Resources/AppIcon.icns')==fingerprint
    # Проверяем итоговые имена через Foundation без запуска и регистрации приложения.
    names=json.loads(subprocess.check_output(['osascript','-l','JavaScript','-e',"""
        function run(args) {
            ObjC.import("Foundation")
            const bundle = $.NSBundle.bundleWithPath(args[0])
            return JSON.stringify([
                $.NSFileManager.defaultManager.displayNameAtPath(args[0]).js,
                bundle.objectForInfoDictionaryKey("CFBundleDisplayName").js,
                bundle.pathForResourceOfType(bundle.objectForInfoDictionaryKey("CFBundleIconFile"),"icns").js
            ])
        }
    """,str(app.resolve())]))
    assert Path(names[2]).resolve()==(c/'Resources/AppIcon.icns').resolve(),app
    assert names[0] in (display,display+'.app') and names[1]==display,(app,names,display)

titles=json.loads(Path('Resources/Translations/kit.json').read_text())
seen=set()
apps=[Path('Info.plist'),*sorted(Path('Sources/Apps').glob('*/Info.plist'))]
for plist in apps:
    hub=plist.parent==Path('.')
    name='Utilitumus' if hub else plist.parent.name
    src=info(plist)
    icon=Path('Resources/AppIcon.icns') if hub else Path('Resources/AppIcons')/(name+'.icns')
    display='Utilitumus' if hub else 'Utilitumus '+titles[src['CFBundleDisplayName']][0]
    assert display.isascii() and (name!='Power' or display=='Utilitumus Battery')
    fingerprint=digest(icon)
    assert fingerprint not in seen, name
    seen.add(fingerprint)
    with tempfile.TemporaryDirectory() as d:
        folder=Path(d)/'test.iconset'
        subprocess.run(['iconutil','-c','iconset',icon,'-o',folder],check=True)
        for n in (16,32,128,256,512):
            for scale in (1,2):
                suffix='' if scale==1 else '@2x'
                png=(folder/f'icon_{n}x{n}{suffix}.png').read_bytes()
                assert int.from_bytes(png[16:20],'big')==int.from_bytes(png[20:24],'big')==n*scale, name
        app=Path(d)/(name+'.app')
        c=app/'Contents'
        (c/'MacOS').mkdir(parents=True)
        (c/'Resources').mkdir()
        shutil.copy(plist,c/'Info.plist')
        shutil.copy('/usr/bin/true',c/'MacOS'/name)
        if hub:
            shutil.copy(icon,c/'Resources/AppIcon.icns')
        else:
            subprocess.run(['bash','scripts/bundle-identity.sh',app],check=True)
        check_bundle(app,src,display,fingerprint)
    if len(sys.argv)==1: continue
    app=Path(sys.argv[1])/('hub' if hub else 'app')/(name+'.app')
    if not app.exists() and not hub: continue
    check_bundle(app,src,display,fingerprint)
    subprocess.run(['codesign','--verify','--deep','--strict',app],check=True)
    print('OK',display)
print(len(seen),'distinct icons')
PY
