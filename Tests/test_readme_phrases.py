#!/usr/bin/env python3
"""Every phrase the READMEs tell people to say is one the app understands, not a search on the web."""
from pathlib import Path
import re, subprocess, tempfile
root=Path(__file__).resolve().parents[1]
# These follow from what was said before, so on their own they mean nothing.
follow={'and on Saturday?','undo','e no sábado?','desfaz'}
phrases=[]
for f in ('README.md','README.pt-BR.md'):
    text=(root/f).read_text()
    news=re.split(r'^## ',text,flags=re.M)
    newest=next(s for s in news if re.match(r'(New in|Novidades da) \d',s))
    said=[l for l in text.splitlines() if l.startswith('> 🗣')]
    assert said, f+': no example phrases found'
    found=[p for s in [newest,*said] for p in re.findall(r'"([^"\n]{4,80})"',s)]
    assert len(found) >= 8, f'{f}: only {len(found)} phrases found'
    phrases+=[p for p in found if p not in follow]
line=next(l for l in (root/'build.sh').read_text().splitlines() if 'main.swift' in l and '-o $TMP' in l)
names=re.findall(r'(\S+\.swift)',line)
with tempfile.TemporaryDirectory(prefix='readme-phrases-') as tmp:
    out=Path(tmp)
    for n in names:
        t=(root/n).read_text()
        if n == 'main.swift':
            assert t.count('@main\nenum Main {') == 1
            t=t.replace('@main\nenum Main {','enum Main {')
        (out/n).write_text(t)
    (out/'Probe.swift').write_text('''import AppKit
@main enum Probe { static func main() {
 while let l = readLine() { print(CommandReader.understand(l)?.title ?? "") }
 exit(0) } }''')
    subprocess.run(['swiftc','-Onone','-suppress-warnings','-swift-version','5','-parse-as-library','-target','arm64-apple-macos14.0',*[str(out/n) for n in names],str(out/'Probe.swift'),'-o',str(out/'probe')],check=True)
    got=subprocess.run([str(out/'probe')],input='\n'.join(phrases)+'\n',capture_output=True,text=True,check=True).stdout.splitlines()
assert len(got) == len(phrases), (len(got),len(phrases))
bad=[p for p,g in zip(phrases,got) if not g]
for p in bad: print('FAIL not understood:',p)
if bad: raise SystemExit(1)
print(f'PASS: {len(phrases)} phrases of the READMEs are understood')
