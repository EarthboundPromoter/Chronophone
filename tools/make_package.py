# Assembles the release zip from build/release: package/Chronophone-<version>.zip. Its root holds lime.dll and
# prism.dll and Chronophone_descriptions.txt (the describe key's words), to sit beside TimeBreak.exe, and a Chronophone folder with the readme, the options guide, the licence and the notices.
# Usage: python -I tools/make_package.py   (after build.cmd)
import os, re, sys, zipfile
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
ver = re.search(r'#define TBA_VERSION "([^"]+)"', open(os.path.join(ROOT, 'src', 'mod.h')).read()).group(1)
lib = os.path.join(ROOT, 'build', 'release', 'lime.dll')
if not os.path.exists(lib): sys.exit('build\\release\\lime.dll is missing: run build.cmd first')
os.makedirs(os.path.join(ROOT, 'package'), exist_ok=True)
out = os.path.join(ROOT, 'package', 'Chronophone-%s.zip' % ver)
items = [(lib, 'lime.dll'), (os.path.join(ROOT, 'third_party', 'prism', 'windows-x64', 'prism.dll'), 'prism.dll')]
items.append((os.path.join(ROOT, 'data', 'Chronophone_descriptions.txt'), 'Chronophone_descriptions.txt'))
for f in ('README.md', 'OPTIONS.md', 'LICENSE', 'THIRD_PARTY_NOTICES.md'):
    if os.path.exists(os.path.join(ROOT, f)): items.append((os.path.join(ROOT, f), 'Chronophone/' + f))
lic = os.path.join(ROOT, 'third_party', 'prism', 'LICENSES')
for r, d, fs in os.walk(lic):
    for f in sorted(fs):
        p = os.path.join(r, f); items.append((p, 'Chronophone/licenses/prism/' + os.path.relpath(p, lic).replace(os.sep, '/')))
items.append((os.path.join(ROOT, 'third_party', 'prism', 'NOTICE'), 'Chronophone/licenses/prism/NOTICE'))
items.append((os.path.join(ROOT, 'third_party', 'minhook', 'LICENSE.txt'), 'Chronophone/licenses/minhook-LICENSE.txt'))
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for src, arc in items: z.write(src, arc)
print('package at', out)
for src, arc in items: print('  ', arc, os.path.getsize(src))
