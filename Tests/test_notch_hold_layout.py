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
light = re.search(r'private var coverLightTop: CGFloat\? \{(.*?)\n    \}', src, re.S)
check(light is not None and 'ui.currentPage == .main ? 0 : nil' in light.group(1), 'cover light: none on the shelf or agents page')
check(light is not None and 'NotchState.activityHeight' in light.group(1), 'cover light: starts below the agents rows')
check('let top = coverLightTop, let art = np.artwork' in src, 'album layer follows coverLightTop')
check('tint: coverLightTop == 0 ? np.accent : NotchInk.candle' in src, 'pane tinted by the cover only when the music is alone')

for key in ['newRequest', 'answerWhenReady', 'answerIt', 'agentWants', 'agentAsks']:
    line = re.search(r'"%s": \[(.*?)\],' % key, src)
    check(line is not None and all('"%s":' % lang in line.group(1) for lang in ['en', 'pt', 'es']), 'copy in en/pt/es: ' + key)

sys.exit(1 if failures else 0)
