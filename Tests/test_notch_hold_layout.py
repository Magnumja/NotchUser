#!/usr/bin/env python3
"""A request arriving while the pointer is in the open notch must not move what is under it.

Source checks on main.swift: the hold is taken when the pointer comes in and let go on closing,
an attention switches pages only when nothing is held, held rows keep their order, new requests go
to the cards below (which grow the notch downward only), and the copy exists in every language.
"""
from pathlib import Path
import re
import sys

src = (Path(__file__).resolve().parents[1] / 'main.swift').read_text()
failures = 0


def check(ok, name):
    global failures
    if not ok:
        print('FAIL: ' + name)
        failures += 1


check('@Published var held: [String]?' in src, 'NotchState keeps the held order')
check(re.search(r'if ui\.expanded && inside && ui\.held == nil && !fileDrag \{\s*ui\.held = activities\.items\.map', src) is not None,
      'hold taken when the pointer comes into the open notch')
check('if !want { ui.held = nil; ui.heldAsked = []; ui.incoming = [] }' in src, 'hold let go when the notch closes')

attention = re.search(r'activities\.onAttention = \{(.*?)\n        \}', src, re.S)
check(attention is not None and '$0.attention()' in attention.group(1), 'attention goes through the controller')
check(attention is not None and 'go(to: .activities)' not in attention.group(1), 'attention never switches pages directly')
check(re.search(r'func attention\(\) \{\s*if ui\.held == nil \{ ui\.go\(to: \.activities\) \}', src) is not None,
      'the agents page comes up only when nothing is held')

section = re.search(r'private var activitySection: some View \{(.*?)\n    \}', src, re.S)
check(section is not None and 'ui.held.map' in section.group(1), 'listed rows follow the held order')
check('let rows = fileDrag ? 0 : min(listed.count, NotchState.maxActivities)' in src, 'row count from the held list')
check('ui.heldAsked.contains(NotchState.askKey($0))' in src, 'a new question does not take over while held')

size = re.search(r'var expandedSize: CGSize \{(.*?)\n    \}', src, re.S)
check(size is not None and size.group(1).count('below') >= 5, 'cards add height below every layout')
check('if !ui.incoming.isEmpty && !ui.mirrorOn && ui.toast == nil {' in src, 'cards drawn after the rest')
motion = src.find('static var incomingMotion')
check(motion >= 0 and 'accessibilityDisplayShouldReduceMotion' in src[motion:motion + 300], 'Reduce Motion: the cards only fade')
check('.announcementRequested' in src, 'VoiceOver hears who asks and what')

# The cover's light only where the music is: whole pane alone, behind the player when shared, none elsewhere.
light = re.search(r'private var coverLight: \(top: CGFloat, bottom: CGFloat\)\? \{(.*?)\n    \}', src, re.S)
body = light.group(1) if light else ''
check("ui.currentPage == .main ? (0, total - incoming) : nil" in body, 'cover light: none on the shelf or agents page')
check('NotchState.activityHeight' in body, 'cover light: starts below the agents rows')
check('ui.showShelf || ui.showLauncher' in body and 'NotchState.mediaHeight' in body, 'cover light: ends before the shelf and shortcuts')
check('let light = coverLight, let art = np.artwork' in src and '.mask(coverMask(light, total: total))' in src, 'album layer cut to the player')
check('tint: coverLight.map { $0.top == 0 && $0.bottom >= total } == true ? np.accent : NotchInk.graphite' in src, 'pane tinted by the cover only when the music is alone')
check('if ui.lyricsMode && settings.lyricsEnabled, let light = coverLight {' in src, 'lyrics glow only where the player is in view')

# Readable everywhere: the active chip's ink by luminance; no sliding text under Reduce Motion.
chip = src[src.find('struct QuickChip'):src.find('final class DragSourceView')]
check('darkTint ? .white : .black' in chip and '0.2126' in chip, 'active chip ink follows its fill')
marquee = src[src.find('struct Marquee'):src.find('struct PanelMaterial')]
check('!reduce && (hover.value || self.rolling)' in marquee, 'Marquee still under Reduce Motion')
check('accessibilityDisplayShouldReduceMotion {' in src[src.find('struct ActivityRow'):src.find('struct Surface<')], 'long command does not roll under Reduce Motion')

# Asking Nusy from the open notch: it closes first, then the typing bubble grows out of it.
check('if let ask = ui.onAsk { ask() } else { CommandBar.shared.show() }' in src, 'the notch button goes through onAsk')
ask = src[src.find('func askNusy()'):src.find('func askNusy()') + 500]
check('heldShut = true' in ask and 'CommandBar.shared.show(fromNotch: true)' in ask and 'asyncAfter' in ask, 'closes, then opens the bar')
check('accessibilityDisplayShouldReduceMotion' in ask, 'Reduce Motion: a short pause only')
check('model.originX = 0.5; model.originY = 0' in src, 'the bar grows from the notch, downward')

for key in ['newRequest', 'answerWhenReady', 'answerIt', 'agentWants', 'agentAsks']:
    line = re.search(r'"%s": \[(.*?)\],' % key, src)
    check(line is not None and all('"%s":' % lang in line.group(1) for lang in ['en', 'pt', 'es']), 'copy in en/pt/es: ' + key)

sys.exit(1 if failures else 0)
