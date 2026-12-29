#!/usr/bin/env python3
"""One ZIP from files of different folders: names that repeat, folders inside, odd names."""
from pathlib import Path
import subprocess, tempfile, zipfile
root=Path(__file__).resolve().parents[1]
main=(root/'main.swift').read_text()
a=main.index('    static func archive(_ urls: [URL], to out: URL) throws -> Bool {'); b=main.index('    private static func completion(_ shelf: Shelf)',a)
code='import Foundation\nenum Z {\n'+main[a:b]+'}\nlet a = CommandLine.arguments\nexit((try? Z.archive(a.dropFirst(2).map { URL(fileURLWithPath: $0) }, to: URL(fileURLWithPath: a[1]))) == true ? 0 : 1)\n'
with tempfile.TemporaryDirectory() as t:
    t=Path(t); (t/'main.swift').write_text(code); exe=t/'x'
    subprocess.run(['swiftc',str(t/'main.swift'),'-o',str(exe)],check=True)
    for d in ('a','b','c/pasta/sub'): (t/d).mkdir(parents=True)
    (t/'a/foto.txt').write_text('1'); (t/'b/foto.txt').write_text('2'); (t/'b/-r.txt').write_text('3'); (t/'c/pasta/sub/x.txt').write_text('4')
    def names(out,*files):
        r=subprocess.run([str(exe),str(t/out),*[str(t/f) for f in files]]); assert r.returncode==0,(out,r.returncode)
        z=zipfile.ZipFile(t/out); return {n:z.read(n).decode() for n in z.namelist() if not n.endswith('/') and not n.startswith('__MACOSX')}
    assert names('1.zip','a/foto.txt','b/foto.txt')=={'foto.txt':'1','foto 2.txt':'2'}
    assert names('2.zip','a/foto.txt','c/pasta')=={'foto.txt':'1','pasta/sub/x.txt':'4'}
    assert names('3.zip','b/foto.txt','b/-r.txt')=={'foto.txt':'2','-r.txt':'3'}
    one=names('4.zip','c/pasta'); assert one.get('pasta/sub/x.txt')=='4',one
    assert (t/'a/foto.txt').read_text()=='1' and (t/'c/pasta/sub/x.txt').exists()
print('OK shelf zip')
