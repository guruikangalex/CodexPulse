"""Verify the native WidgetKit startup path, not just PlugInKit registration."""

import plistlib
import re
import subprocess
import sys
from pathlib import Path

def output(*args):
    return subprocess.check_output(args,text=True)

def verify(app):
    host=app/'Contents'
    ext=host/'PlugIns/PulseWidget.appex/Contents'
    a,b=(plistlib.loads((p/'Info.plist').read_bytes()) for p in (host,ext))
    assert a['CFBundleVersion']==b['CFBundleVersion'], 'Different app and extension builds'
    assert b['CFBundleIdentifier']==a['CFBundleIdentifier']+'.widget'
    assert b['NSExtension']['NSExtensionPointIdentifier']=='com.apple.widgetkit-extension'
    exe=ext/'MacOS'/b['CFBundleExecutable']
    meta=output('otool','-l',exe)
    assert 'sectname __swift5_entry' in meta,'Swift @main metadata missing'
    offset=int(re.search(r'entryoff (\d+)',meta)[1])
    base=int(re.search(r'segname __TEXT\s+vmaddr (0x\w+)',meta)[1],16)
    address=base+offset
    assert any(int(l.split()[0],16)==address and l.split()[-1]=='_NSExtensionMain'
               for l in output('otool','-Iv',exe).splitlines() if '_NSExtensionMain' in l), 'Widget must start via NSExtensionMain'
    subprocess.run(['codesign','--verify','--deep',app],check=True)
    print(f"Build {a['CFBundleVersion']}: signed host and extension, entry {address:#x} NSExtensionMain, Swift @main present")

if __name__=='__main__':
    verify(Path(sys.argv[1] if len(sys.argv)>1 else 'Codex Pulse.app'))
