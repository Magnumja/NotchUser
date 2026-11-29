#!/usr/bin/env python3
"""Which artist or song is meant, from saved answers. No network, nothing plays."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
pure = (root / 'NusyMusic.swift').read_text().split('    // MARK: Asking', 1)[0].replace('import AppKit', 'import Foundation') + '}\n'
code = 'enum NusyCommandIntent { struct Music {} }\n' + pure + r'''
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
func d(_ s: String) -> Data { Data(s.utf8) }
check(NusyMusic.alike("The Weeknd", "the weekend") && NusyMusic.alike("Beyoncé", "beyonce") && !NusyMusic.alike("Queen", "Quest") && !NusyMusic.alike("U2", "B2"), "names")
check(NusyMusic.artist(d(#"{"data":[{"name":"The Weekend","nb_fan":30},{"name":"The Weeknd","nb_fan":14000000},{"name":"Michael Gray","nb_fan":7000}]}"#), asked: "the weekend") == "The Weeknd", "the one people mean")
check(NusyMusic.artist(d(#"{"data":[{"name":"Anitta","nb_fan":7000000},{"name":"Anita","nb_fan":9000}]}"#), asked: "anita") == "Anitta", "misspelled")
check(NusyMusic.artist(d(#"{"data":[]}"#), asked: "x") == nil && NusyMusic.artist(d("x"), asked: "x") == nil, "nothing")
check(NusyMusic.song(d(#"{"data":[{"title":"Blinding Lights","artist":{"name":"The Weeknd"},"album":{"title":"After Hours"}}]}"#))?.artist == "The Weeknd", "song")
check(NusyMusic.ids(d(#"{"query":{"search":[{"title":"Q1"},{"title":"x|y"},{"title":"Q22"}]}}"#)) == ["Q1", "Q22"], "only real ids")
let e = d(#"{"entities":{"Q1":{"claims":{"P175":[{"mainsnak":{"datavalue":{"value":{"id":"Q9"}}}}]}},"Q2":{"claims":{"P175":[{"mainsnak":{"datavalue":{"value":{"id":"Q5"}}}}],"P2207":[{"rank":"deprecated","mainsnak":{"datavalue":{"value":"old"}}},{"rank":"normal","mainsnak":{"datavalue":{"value":"0VjIjW4GlUZAMYd2vXMi3b"}}}]}}}}"#)
check(NusyMusic.claim(e, "P2207", order: ["Q1", "Q2"], by: "Q5")?.value == "0VjIjW4GlUZAMYd2vXMi3b", "by the right performer, not a withdrawn address")
check(NusyMusic.claim(e, "P2207", order: ["Q1", "Q2"], by: "Q9") == nil, "another performer's song isn't played instead")
check(NusyMusic.brainz(d(#"{"artists":[{"id":"a","name":"The Weekend Pilots","score":100},{"id":"b","name":"The Weeknd","score":98}]}"#), named: "The Weeknd") == "b", "second source")
check(NusyMusic.spotifyArtist(d(#"{"relations":[{"url":{"resource":"https://x.com"}},{"url":{"resource":"https://open.spotify.com/artist/1Xyo4u8uXC1ZmMpatF05PJ"}}]}"#)) == "spotify:artist:1Xyo4u8uXC1ZmMpatF05PJ", "its address")
check(NusyMusic.validURI("spotify:artist:1Xyo4u8uXC1ZmMpatF05PJ") && !NusyMusic.validURI("spotify:artist:x\" to quit --") && !NusyMusic.validURI("spotify:user:1Xyo4u8uXC1ZmMpatF05PJ"), "only real addresses reach the script")
print("PASS: artists and songs are the ones meant; only checked addresses play")
'''
with tempfile.TemporaryDirectory(prefix='music-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(p), '-o', str(exe)], check=True); subprocess.run([str(exe)], check=True)
