#!/usr/bin/env python3
"""Lyrics are asked for again once the song's length is known: without it, any version could be picked."""
from pathlib import Path
import subprocess, tempfile
main=(Path(__file__).resolve().parents[1]/'main.swift').read_text()
a=main.index('    static func needsLoad('); b=main.index('\n    }\n',a)+7
code='enum L {\n'+main[a:b]+'''}
precondition(L.needsLoad("b", had: "a", duration: 0, used: 200))
precondition(L.needsLoad("a", had: "a", duration: 200, used: 0))
precondition(!L.needsLoad("a", had: "a", duration: 0, used: 0))
precondition(!L.needsLoad("a", had: "a", duration: 201, used: 200))
print("OK lyrics loading")
'''
with tempfile.TemporaryDirectory() as t:
    f=Path(t)/'main.swift'; f.write_text(code); exe=Path(t)/'x'
    subprocess.run(['swiftc',str(f),'-o',str(exe)],check=True)
    raise SystemExit(subprocess.run([str(exe)]).returncode)
