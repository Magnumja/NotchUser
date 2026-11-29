#!/usr/bin/env python3
"""Spotify sign-in and library requests, without any network."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
wire = (root / 'SpotifyAccount.swift').read_text().split('@MainActor\nfinal class SpotifyAccount', 1)[0].replace('import AppKit\n', '').replace('import SwiftUI\n', '')
code = wire + r'''
import Foundation
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); exit(1) } }
// RFC 7636, appendix B.
check(SpotifyWire.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM", "PKCE")
let u = SpotifyWire.authorizeURL(client: "c", port: 5123, challenge: "x", state: "s").absoluteString
check(u.hasPrefix("https://accounts.spotify.com/authorize?") && u.contains("127.0.0.1:5123/callback") && u.contains("S256") && !u.contains("secret"), u)
check(SpotifyWire.callback("GET /callback?code=abc&state=s HTTP/1.1\r\nHost: x\r\n\r\n", state: "s") == .code("abc"), "code")
check(SpotifyWire.callback("GET /callback?error=access_denied&state=s HTTP/1.1", state: "s") == .denied, "denied")
for bad in ["GET /callback?code=abc&state=other HTTP/1.1", "GET /callback?code=abc HTTP/1.1", "POST /callback?code=abc&state=s HTTP/1.1", "GET /else?code=a&state=s HTTP/1.1", "", "\r\n", "GET"] {
    check(SpotifyWire.callback(bad, state: "s") == .notOurs, bad)
}
check(SpotifyWire.redirect == SpotifyWire.redirectURI(SpotifyWire.port), "the registered address is the one used")
check(SpotifyWire.library("GET", "spotify:track:1234567890123456789012").absoluteString.hasPrefix("https://api.spotify.com/v1/me/library/contains?uris=spotify:track:"), "contains")
check(SpotifyWire.library("PUT", "spotify:track:1234567890123456789012").path == "/v1/me/library", "save")
check(SpotifyWire.validTrack("spotify:track:4uLU6hMCjMI75M1A2tKUQC") && !SpotifyWire.validTrack("spotify:local:a:b:c:1") && !SpotifyWire.validTrack("spotify:track:4uLU6hMCjMI75M1A2tKUQC,spotify:track:x"), "track")
check(SpotifyWire.validClientID(String(repeating: "a1", count: 16)) && !SpotifyWire.validClientID("a1"), "client")
check(String(decoding: SpotifyWire.form([("a", "b&c=d"), ("e", "f+g")]), as: UTF8.self) == "a=b%26c%3Dd&e=f%2Bg", "form")
check(SpotifyWire.player("shuffle", "true").absoluteString == "https://api.spotify.com/v1/me/player/shuffle?state=true", "shuffle")
let on = SpotifyWire.modes(Data(#"{"shuffle_state":true,"repeat_state":"track"}"#.utf8))
check(on?.shuffle == true && on?.state == "track", "modes")
check(SpotifyWire.modes(Data()) == nil && SpotifyWire.modes(Data(#"{"shuffle_state":true,"repeat_state":"x"}"#.utf8)) == nil, "no device")
print("PASS: Spotify sign-in accepts only its own answer; library requests are well formed")
'''
with tempfile.TemporaryDirectory(prefix='spotify-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc', '-swift-version', '5', str(p), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
