#!/usr/bin/env python3
"""Production floating bubble geometry and outline; no microphone or live windows."""
from pathlib import Path
import subprocess,tempfile,sys
root=Path(__file__).resolve().parents[1]
code=r'''import AppKit
import SwiftUI
struct NusyAction: Equatable { var title="" }
struct NusyActionRow: View { let actions:[NusyAction]; var body: some View { EmptyView() } }
func check(_ yes:Bool,_ text:String) { if !yes { fatalError(text) } }
let screen=CGRect(x:0,y:0,width:900,height:650)
let mascot=CGRect(x:650,y:260,width:60,height:30)
let layout=NusyThoughtLayout.place("Ouvindo…",mascot:mascot,visible:screen)
check(layout.above,"bubble prefers space above the companion")
check(layout.frame.midY > mascot.midY,"bubble is anchored to floating companion, not screen top")
check(abs(layout.frame.minX+layout.tip.x-mascot.midX)<1,"tail points at the actual companion")
check(layout.frame.minY+layout.tip.y >= mascot.maxY,"tail never overlaps the eyes")
check(!layout.showsScrolling,"short listening state fits")
let compact=NusyThoughtLayout.place("Não entendi muito bem.\nPoderia repetir?",mascot:mascot,visible:screen)
check(compact.body.height <= 70,"two-line reply stays compact without phantom extra lines")
check(NusyThoughtLayout.path(layout).boundingBox.width > 100,"rounded drop outline exists")
for origin in [CGPoint(x:0,y:0),CGPoint(x:840,y:0),CGPoint(x:0,y:620),CGPoint(x:840,y:620)] {
 let box=CGRect(origin:origin,size:mascot.size)
 let m=NusyThoughtLayout.place("Não entendi muito bem.\nPoderia repetir?",mascot:box,visible:screen)
 check(screen.contains(m.frame),"bubble stays inside every screen corner")
 check(m.frame.minX+m.tip.x >= box.minX && m.frame.minX+m.tip.x <= box.maxX,"tip remains pointed at companion near side edges")
}
let top=NusyThoughtLayout.place("Ouvindo…",mascot:CGRect(x:300,y:610,width:60,height:30),visible:screen)
check(!top.above,"near the menu bar, the bubble opens below")
let moved=NusyThoughtLayout.place("Ouvindo…",mascot:mascot.offsetBy(dx:-280,dy:-100),visible:screen)
check(moved.frame != layout.frame,"dragged companion moves bubble geometry")
let long=NusyThoughtLayout.place(String(repeating:"Uma resposta longa e legível. ",count:180),mascot:mascot,visible:screen)
check(screen.contains(long.frame) && long.showsScrolling,"long answers scroll instead of leaving screen")
let other=CGRect(x:-1600,y:100,width:1400,height:800)
let secondary=NusyThoughtLayout.place("Ouvindo…",mascot:CGRect(x:-1500,y:600,width:60,height:30),visible:other)
check(other.contains(secondary.frame),"secondary displays with negative origins are supported")
if CommandLine.arguments.count>1 {
 let width=980,height=540
 let context=CGContext(data:nil,width:width*2,height:height*2,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 context.scaleBy(x:2,y:2);context.setFillColor(NSColor(white:0.16,alpha:1).cgColor);context.fill(CGRect(x:0,y:0,width:width,height:height))
 NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(cgContext:context,flipped:false)
 let examples=[("Ouvindo…",CGRect(x:200,y:180,width:60,height:30)),("Não entendi muito bem.\nPoderia repetir?",CGRect(x:690,y:380,width:60,height:30))]
 for (text,anchor) in examples {
  let localScreen=CGRect(x:anchor.minX<500 ? 20:510,y:30,width:450,height:460)
  let bubble=NusyThoughtLayout.place(text,mascot:anchor,visible:localScreen)
  context.saveGState();context.translateBy(x:bubble.frame.minX,y:bubble.frame.minY)
  context.addPath(NusyThoughtLayout.path(bubble));context.setFillColor(NSColor(white:0.035,alpha:1).cgColor);context.fillPath()
  let paragraph=NSMutableParagraphStyle();paragraph.alignment = .center;paragraph.lineSpacing=3
  (text as NSString).draw(in:bubble.textRect,withAttributes:[.font:NSFont.systemFont(ofSize:15,weight:.medium),.foregroundColor:NSColor.white,.paragraphStyle:paragraph])
  context.restoreGState()
  context.setFillColor(NSColor(white:0.97,alpha:1).cgColor);context.addPath(CGPath(roundedRect:anchor,cornerWidth:15,cornerHeight:15,transform:nil));context.fillPath()
  for x in [anchor.midX-12,anchor.midX+7] {context.setFillColor(NSColor.black.cgColor);context.fillEllipse(in:CGRect(x:x,y:anchor.midY-6,width:6,height:12))}
 }
 NSGraphicsContext.restoreGraphicsState()
 let png=NSBitmapImageRep(cgImage:context.makeImage()!).representation(using:.png,properties:[:])!
 try png.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
}
print("PASS: drop outline, mascot anchoring, edge flips, dragging, long-text scrolling and multiple displays")
'''
with tempfile.TemporaryDirectory(prefix='nusy-thought-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc',str(root/'NusyAIPlan.swift'), str(root/'NusyThoughtBubble.swift'),str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)]+([str(root/'Reports/nusy-thought-bubble.png')] if '--preview' in sys.argv else []),check=True)
