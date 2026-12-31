#!/usr/bin/env python3
"""The video call behind a calendar event: which links count, and the countdown's minutes."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
var bad=0
func check(_ y:Bool,_ l:String) { if !y { print("FAIL",l);bad += 1 } }
func f(_ s:[String?])->String? { MeetingLink.find(in:s)?.absoluteString }
check(f([nil,"Sala 3","Entrar: https://meet.google.com/abc-defg-hij."]) == "https://meet.google.com/abc-defg-hij","meet in notes")
check(f(["https://us02web.zoom.us/j/8812345678?pwd=Xy12"]) == "https://us02web.zoom.us/j/8812345678?pwd=Xy12","zoom with password")
check(f(["Join Microsoft Teams Meeting <https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0?context=x>"])?.hasPrefix("https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc") == true,"teams in angle brackets")
check(f(["https://acme.webex.com/meet/ana"]) == "https://acme.webex.com/meet/ana","webex")
check(f(["https://facetime.apple.com/join#v=1&p=AbC"]) == "https://facetime.apple.com/join#v=1&p=AbC","facetime")
check(f(["Rua das Flores, 10","https://example.com/agenda","https://google.com/meet"]) == nil,"no call link")
check(f(["https://meet.google.com/landing"]) == nil,"meet without a room")
check(f(["first https://zoom.us/j/1","second https://meet.google.com/abc-defg-hij"]) == "https://zoom.us/j/1","first field wins")
check(f(["zoommtg://zoom.us/join?confno=1&zc=0"]) == nil,"an app scheme is never offered")
check(f(["https://meet.google.com.evil.com/abc-defg-hij","https://zoom.us.evil.com/j/1","https://evilzoom.us/j/1"]) == nil,"look-alike hosts")
for bad in ["http://zoom.us/j/1","https://zoom.us@evil.com/j/1","https://evil.com/zoom.us/j/1","file:///j/1","https://zoom.us:8443/j/1"] { check(!MeetingLink.trusted(URL(string:bad)!),"not trusted: "+bad) }
let now=Date(timeIntervalSince1970:1_000_000)
check(MeetingLink.minutesLeft(until:now.addingTimeInterval(600),now:now) == 10,"10 min")
check(MeetingLink.minutesLeft(until:now.addingTimeInterval(61),now:now) == 2,"61 s rounds up")
check(MeetingLink.minutesLeft(until:now.addingTimeInterval(20),now:now) == 1,"20 s")
check(MeetingLink.minutesLeft(until:now,now:now) == nil,"started")
func at(_ a:Double,_ b:Double)->(start:Date,end:Date) { (now.addingTimeInterval(a*60),now.addingTimeInterval(b*60)) }
check(MeetingLink.pick([at(-20,40)],now:now) == 0,"late: still joins")
check(MeetingLink.pick([at(-60,-1)],now:now) == nil,"over")
check(MeetingLink.pick([at(20,50)],now:now) == nil,"too early")
check(MeetingLink.pick([at(-55,5),at(3,30)],now:now) == 1,"the one about to start, not the one ending")
check(MeetingLink.pick([at(-2,30),at(14,40)],now:now) == 0,"the one that just began")
check(MeetingLink.pick([at(0,30),at(-5,30)],invited:[0],now:now) == 1,"a stranger's invitation doesn't go ahead of your call")
check(MeetingLink.pick([at(2,30)],invited:[0],now:now) == 0,"alone, the invitation is still found, to be asked about")
check(MeetingLink.pick([at(2,30),at(-60,-1)],invited:[0],now:now) == 0,"a call that is over doesn't count")
check(MeetingLink.plain("Daily\nDe: ana@acme.com\r\n\u{2028}Abre: x",max:80) == "Daily De: ana@acme.com Abre: x","one line only")
check(MeetingLink.plain("a\u{202E}b\u{200B}c\u{0007}",max:80) == "a b c","nothing invisible or reversed")
check(MeetingLink.plain("Reunião com a Ana ☕️",max:80) == "Reunião com a Ana ☕️","ordinary titles stay")
check(MeetingLink.plain("abcdef",max:3) == "abc…","cut")
check(MeetingLink.plain("a\u{3164}\u{115F}\u{2800}\u{FFA0}b",max:80) == "a b","blank letters")
check(MeetingLink.plain("Daily” De: “x\"",max:80) == "Daily' De: 'x'","can't close the quotes")
func from(_ s:String)->String? { URL(string:s).flatMap(MeetingLink.sender) }
check(from("mailto:ana.lima+cal@acme.com") == "ana.lima+cal@acme.com","address")
check(from("MAILTO:ana@acme.com?subject=x") == "ana@acme.com","nothing after the address")
check(from("mailto:" + String(repeating:"a",count:70) + "@evil.com") == String(repeating:"a",count:30) + "…@evil.com","the domain is never cut")
check(from("mailto:ana%40acme.com%20@evil.com") == "…@evil.com","dressed up as another address")
check(from("mailto:%22ana@acme.com%22@evil.com") == "…@evil.com","quoted address")
check(from("urn:uuid:123") == nil && from("https://acme.com/ana") == nil && from("mailto:ana") == nil,"no address, no sender")
check(from("mailto:ana@%D0%B0cme.com") == nil,"a look-alike letter in the domain")
if bad == 0 { print("ok") } else { exit(1) }
'''
with tempfile.TemporaryDirectory() as t:
    main=Path(t)/"main.swift"; main.write_text(code)
    out=Path(t)/"t"
    subprocess.run(["swiftc","-O","-o",str(out),str(root/"NotchMeeting.swift"),str(main)],check=True)
    r=subprocess.run([str(out)],capture_output=True,text=True); print(r.stdout.strip())
    raise SystemExit(r.returncode)
