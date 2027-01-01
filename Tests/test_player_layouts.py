#!/usr/bin/env python3
"""Player layouts: Studio (default), Cinematic and the classic player.

1. PlayerLayoutModel.swift alone, run for real: the stored preference (default, invalid values,
   persistence through UserDefaults), each layout's height, the clock (hours, unknown length),
   the wave (40-70 bars, the same pattern for the same song, a different one for another), seeking.
2. How the app wires it (read from the source): Settings, the panel's height, the lyrics, the
   preview's example song, the launcher, Settings → Appearance, the three languages, the build.
"""
from pathlib import Path
import re, subprocess, sys, tempfile
root = Path(__file__).resolve().parents[1]
failures = []
def check(ok, why):
    if not ok:
        failures.append(why); print('FAIL: ' + why)

program = r'''
import Foundation
import CoreGraphics
func check(_ ok: Bool, _ why: String) { if !ok { print("FAIL: " + why); exit(1) } }

// The preference: Studio when nothing is stored, when something unknown is, and it survives a restart.
check(PlayerLayout.stored(nil) == .studio, "nothing stored: Studio")
check(PlayerLayout.stored("") == .studio, "empty: Studio")
check(PlayerLayout.stored("vinyl") == .studio, "unknown value: Studio")
check(PlayerLayout.stored("STUDIO") == .studio && PlayerLayout.stored("Cinematic") == .studio, "case matters, falls back safely")
check(PlayerLayout.stored("cinematic") == .cinematic && PlayerLayout.stored("classic") == .classic, "known values kept")
let suite = "notchuser.test.layouts.\(getpid())"
let d = UserDefaults(suiteName: suite)!
check(PlayerLayout.stored(d.string(forKey: PlayerLayout.key)) == .studio, "fresh install: Studio")
d.set(PlayerLayout.cinematic.rawValue, forKey: PlayerLayout.key)
let again = UserDefaults(suiteName: suite)!
check(PlayerLayout.stored(again.string(forKey: PlayerLayout.key)) == .cinematic, "chosen layout persists")
again.set(42, forKey: PlayerLayout.key)
check(PlayerLayout.stored(again.string(forKey: PlayerLayout.key)) == .studio, "a number stored by mistake: Studio")
UserDefaults().removePersistentDomain(forName: suite)
check(Set(PlayerLayout.allCases.map(\.rawValue)) == ["studio", "cinematic", "classic"], "three layouts")

// What Spotify sends at a pause: no cover, then the same one. It must neither fade in again nor be let go later.
var k = CoverKeeper()
check(k.arrived("a"), "the first cover shows")
var ask = k.gone()
check(!k.arrived("a"), "the same cover again is not a new one")
check(!k.expired(ask), "it came back: it stays")
ask = k.gone(); check(k.arrived("b"), "the next song's cover shows"); check(!k.expired(ask), "and stays")
let first = k.gone(), second = k.gone()
check(!k.expired(first) && k.expired(second), "a song without a cover: the old one goes, once")
check(k.arrived("b"), "and can come back")

// Heights: the classic one keeps its 124; the others fit what they draw.
check(PlayerLayout.classic.mediaHeight == 124, "classic height unchanged")
check(PlayerLayout.studio.mediaHeight >= PlayerLayout.studioCover + 12, "Studio holds its cover with air")
check(PlayerLayout.cinematic.mediaHeight >= 70 + 20 + 4 + 42, "Cinematic holds header, progress and controls")
check(PlayerLayout.allCases.allSatisfy { $0.mediaHeight <= 150 }, "no layout makes the notch huge")

// Clock: podcasts over an hour, unknown length, never negative.
check(PlayerClock.label(0) == "0:00" && PlayerClock.label(132.9) == "2:12", "minutes")
check(PlayerClock.label(3725) == "1:02:05", "hours")
check(PlayerClock.label(-5) == "0:00" && PlayerClock.label(.nan) == "--:--", "bad input")
check(PlayerClock.remaining(position: 132, duration: 381) == "-4:09", "remaining")
check(PlayerClock.remaining(position: 10, duration: 0) == "--:--", "unknown length: dashes")
check(PlayerClock.remaining(position: 500, duration: 381) == "-0:00", "past the end: zero")
check(PlayerClock.remaining(position: 60, duration: 7260) == "-2:00:00", "long podcast remaining")
check(PlayerClock.fraction(position: 50, duration: 0) == 0 && PlayerClock.fraction(position: 500, duration: 100) == 1
      && PlayerClock.fraction(position: -3, duration: 100) == 0, "fraction clamped")
check(PlayerClock.spoken(position: 132, duration: 381, of: "de") == "2:12 de 6:21", "VoiceOver value")

// Wave: as many bars as fit, 40 to 70; the same song draws the same; another song differs.
check(WaveBars.count(for: 0) == 40 && WaveBars.count(for: 10) == 40 && WaveBars.count(for: 10_000) == 70, "bar count bounds")
let n = WaveBars.count(for: 288)
check(n >= 55 && n <= 70, "Studio's column: \(n) bars")
let a = WaveBars.heights(for: "These Days\nBon Jovi", count: n)
let b = WaveBars.heights(seed: WaveBars.seed("These Days\nBon Jovi"), count: n)
let c = WaveBars.heights(for: "Blue in Green\nMiles Davis", count: n)
check(a == b, "same song, same bars (cache and fresh agree)")
check(a != c, "different song, different bars")
check(a.count == n && a.allSatisfy { $0 >= 0.18 && $0 <= 1 }, "heights in range")
check(Set(a.map { Int($0 * 20) }).count > 5, "varied, not flat")
check(WaveBars.seed("x") == 0xaf63f54c86021707, "FNV-1a is stable across launches")
check(WaveBars.heights(seed: 0, count: 5).count == 5 && WaveBars.heights(seed: 1, count: 0).isEmpty, "edge counts")

// Seeking: where a click lands, clamped to the bar.
check(WaveBars.fraction(x: 144, width: 288) == 0.5, "middle")
check(WaveBars.fraction(x: -20, width: 288) == 0 && WaveBars.fraction(x: 400, width: 288) == 1, "outside clamps")
check(WaveBars.fraction(x: 10, width: 0) == 0, "no width")

// The preview's song is made up and short.
check(DemoTrack.position < DemoTrack.duration && DemoTrack.seconds >= 2.5 && DemoTrack.seconds <= 5, "demo song")
print("model ok")
'''

with tempfile.TemporaryDirectory() as t:
    p = Path(t) / 'main.swift'
    p.write_text(program)
    exe = Path(t) / 'run'
    r = subprocess.run(['swiftc', str(p), str(root / 'PlayerLayoutModel.swift'), '-o', str(exe)], capture_output=True, text=True)
    check(r.returncode == 0, 'model compiles alone: ' + r.stderr[-800:])
    if r.returncode == 0:
        out = subprocess.run([str(exe)], capture_output=True, text=True)
        check(out.returncode == 0 and 'model ok' in out.stdout, 'model behaviour: ' + out.stdout + out.stderr)

src = (root / 'main.swift').read_text()
views = (root / 'PlayerLayouts.swift').read_text()
model = (root / 'PlayerLayoutModel.swift').read_text()
settings_view = (root / 'SettingsView.swift').read_text()
build = (root / 'build.sh').read_text()

# Settings: loaded safely, written on change, independent of style and backdrop.
check('playerLayout = PlayerLayout.stored(d.string(forKey: PlayerLayout.key))' in src, 'Settings loads through stored()')
check('@Published var playerLayout: PlayerLayout { didSet { d.set(playerLayout.rawValue, forKey: PlayerLayout.key) } }' in src, 'Settings saves the choice')
check('static var mediaHeight: CGFloat { Settings.shared.playerLayout.mediaHeight }' in src, 'one height for panel, pages and hover zones')
check('PlayerLayout.allCases.map(\\.mediaHeight).max()' in src, 'the window is sized for the tallest layout')

# The music section: all three layouts, lyrics first, back to the chosen layout after them.
media = src[src.find('    private var mediaSection: some View {'):src.find('    private var lyricsButton: some View {')]
for case in ['case .studio: studioPlayer', 'case .cinematic: cinematicPlayer', 'case .classic: fullPlayer']:
    check(case in media, 'mediaSection: ' + case)
check(media.find('lyricsPlayer') < media.find('studioPlayer'), 'lyrics take over any layout')
check('.frame(height: NotchState.mediaHeight)' in media, 'section height from the layout')

studio = src[src.find('    private var studioPlayer: some View {'):src.find('    private var cinematicPlayer: some View {')]
cine = src[src.find('    private var cinematicPlayer: some View {'):src.find('    private var fullPlayer: some View {')]
for name, body in [('Studio', studio), ('Cinematic', cine)]:
    check('np.playPause()' in body and 'np.previous()' in body and 'np.next()' in body, name + ': transport')
    check('VolumeControl(open: volumeOpen' in body, name + ': volume')
    check('shuffleButton(' in body and 'repeatButton(' in body and 'likeButton(' in body, name + ': favorite, shuffle, repeat')
    check('lyricsButton' in body, name + ': lyrics button when on')
    check('sourceSwitcher' in body, name + ': source app icon')
    check('.disabled(!np.canControl || t.demo)' in body, name + ': controls follow what the source allows')
    check('np.seek(to: $0 * t.duration)' in body, name + ': seeking')
    check('paused: !t.playing || t.demo' in body, name + ': no clock while paused')
    check('Marquee(text: t.title' in body, name + ': long titles roll (and stay still under Reduce Motion)')
check('StudioCover(' in studio and 'StudioWave(' in studio and 'np.openPlayer()' in studio, 'Studio: cover opens the app, wave')
check('CinematicArt(' in cine and 'PlayDisc(' in cine and 'CineProgress(' in cine, 'Cinematic: picture, disc, line')

# Example song for the preview: shown only with nothing playing, never sent to a player.
check('let demo = !np.hasMedia && Date() < demoUntil' in src and 'let showMedia = (np.hasMedia || demo) && !fileDrag' in src, 'demo only without music')
check('if ui.demoPlayer && !np.hasMedia { return .demo(' in src, 'demo track only without music')
check("let layout = note.object as? String == PlayerLayout.key" in src and 'c.demoUntil = c.previewUntil' in src, 'picking a layout previews it')
check('NotificationCenter.default.post(name: Settings.previewRequested, object: PlayerLayout.key)' in views, 'the picker asks for the preview')
check('enabled: !t.demo && t.duration > 0' in studio and 'enabled: !t.demo && t.duration > 0' in cine, 'demo progress cannot seek')

# Nothing new listens, records or goes online.
for word in ['URLSession', 'AVAudio', 'AVCapture', 'SCStream', 'SFSpeech', 'URLRequest']:
    check(word not in views and word not in model, 'no %s in the layouts' % word)

# Accessibility: one slider each, selected state on the cards, a dot as well as color.
check(views.count('.accessibilityElement(children: .ignore)') >= 2 and views.count('.accessibilityAdjustableAction') >= 2, 'progress is one adjustable control')
check('.accessibilityAddTraits(on ? .isSelected : [])' in views, 'cards say which is chosen')
check('struct ActiveDot' in views and '.modifier(ActiveDot(' in src, 'shuffle/repeat on: color and a dot')
check(views.count('reduceMotion') >= 4, 'Reduce Motion: no scale on the cover, disc and cards')

# Launcher: flat only in Studio; every function still there.
launcher = src[src.find('struct LauncherView: View {'):src.find('struct LaunchTile: View {')]
check('flat: settings.playerLayout == .studio' in src, 'launcher flat in Studio only')
for f in ['awakeButton', 'Launcher.lockScreen()', 'QuickNote.shared.show()', 'launcher.shortcuts', 'launcher.remove(item)', 'pane: .addons', 'ScrollView(.horizontal']:
    check(f in launcher, 'launcher keeps ' + f)

# Settings → Appearance, search, three languages, the build.
check('SettingsSectionCard(L("playerLayout")) { PlayerLayoutPicker() }' in settings_view, 'Appearance has the layout section')
check(settings_view.find('StylePicker()') < settings_view.find('PlayerLayoutPicker()'), 'after Style')
check('.init(title: L("playerLayout"), pane: .appearance' in settings_view, 'searchable')
for key in ['playerLayout', 'layout.studio', 'layout.cinematic', 'layout.classic', 'layoutHint.studio', 'layoutHint.cinematic',
            'layoutHint.classic', 'layoutWaveNote', 'progress', 'progressOf']:
    line = re.search(r'"%s": \[(.*?)\],' % re.escape(key), src, re.S)
    check(line is not None and all('"%s":' % lang in line.group(1) for lang in ['en', 'pt', 'es']), 'copy in en/pt/es: ' + key)
for key in ['layout.studio', 'layout.cinematic']:
    line = re.search(r'"%s": \[(.*?)\],' % re.escape(key), src)
    names = set(re.findall(r'": "([^"]+)"', line.group(1))) if line else set()
    check(len(names) == 1, key + ': same name in every language')
compile_line = next(l for l in build.splitlines() if 'main.swift' in l and '-o $TMP' in l)
check('PlayerLayoutModel.swift' in compile_line and 'PlayerLayouts.swift' in compile_line, 'build.sh compiles the new files')

sys.exit(1 if failures else 0)
