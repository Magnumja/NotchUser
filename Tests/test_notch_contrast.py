#!/usr/bin/env python3
"""A bright cover behind the player is shown fainter, so white text over it keeps its contrast."""
from pathlib import Path
import subprocess, tempfile, os
root=Path(__file__).resolve().parents[1]
code=r'''import AppKit
var bad=0
func check(_ y:Bool,_ l:String) { if !y { print("FAIL",l);bad += 1 } }
func cover(_ c:NSColor)->NSImage { let i=NSImage(size:NSSize(width:64,height:64));i.lockFocus();c.setFill();NSRect(x:0,y:0,width:64,height:64).fill();i.unlockFocus();return i }
func contrast(_ bg:Double)->Double { (1.0+0.05)/(bg+0.05) }
let pane=0.03
for (name,c) in [("white",NSColor.white),("yellow",NSColor.yellow),("light gray",NSColor(white:0.85,alpha:1))] {
  let l=CoverShade.luminance(cover(c))
  for base in [0.4,0.55] { let a=CoverShade.opacity(base:base,luminance:l); let bg=a*l+(1-a)*pane
    check(contrast(bg) >= 4.4,"\(name) base \(base): contrast \(contrast(bg))") }
}
let dark=CoverShade.luminance(cover(NSColor(red:0.2,green:0.1,blue:0.3,alpha:1)))
check(CoverShade.opacity(base:0.4,luminance:dark) == 0.4,"a dark cover keeps its full light")
check(CoverShade.luminance(cover(.black)) < 0.01,"black is dark")
check(CoverShade.luminance(cover(.white)) > 0.95,"white is bright")
if bad == 0 { print("ok") } else { exit(1) }
'''
with tempfile.TemporaryDirectory() as t:
    m=Path(t)/"main.swift"; m.write_text(code); out=Path(t)/"t"
    subprocess.run(["swiftc","-o",str(out),str(root/"NotchContrast.swift"),str(m)],check=True)
    r=subprocess.run([str(out)],capture_output=True,text=True); print(r.stdout.strip(), r.stderr.strip())
    raise SystemExit(r.returncode)
