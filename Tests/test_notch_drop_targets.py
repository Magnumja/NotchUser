#!/usr/bin/env python3
"""Carrying something into the notch: what is lit is what happens when it is let go.

Source checks on main.swift: one surface with both names always shown, the shortcut decided by the
divider line alone (no slack past the drawn target), the lit state not depending on the accent
color, no scale that would draw a target bigger than it receives, and the copy in en/pt/es.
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


drop = re.search(r'struct NotchDrop: DropDelegate \{(.*?)\n\}', src, re.S)
check(drop is not None, 'NotchDrop exists')
body = drop.group(1) if drop else ''
check('insetBy' not in body, 'no slack around the shortcut target')
check('info.location.x >= ui.shortcutZone.minX - 0.5' in body, 'the divider splits shelf and shortcut, top to bottom')
check('Launcher.shared.accept' in body and 'shelf.accept' in body, 'both destinations still accept')

surface = re.search(r'private var dropSurface: some View \{(.*?)\n    \}\n', src, re.S)
check(surface is not None, 'one drop surface')
s = surface.group(1) if surface else ''
check('L("shelfTarget")' in s and 'L("dropShortcut")' in s, 'both names shown the whole time')
check('if settings.launcherEnabled' in s, 'only the shelf with shortcuts off')
check('np.accent' not in s, 'lit state does not depend on the accent')
check('shortcutDropZone' not in src and 'private var dropZone' not in src, 'old separate zones are gone')

target = re.search(r'struct DropTarget: View \{(.*?)\n\}', src, re.S)
t = target.group(1) if target else ''
check('strokeBorder(Color.white.opacity(on ? 0.9 : 0)' in t, 'lit: solid outline')
check('fill(Color.white.opacity(on ? 0.17 : 0))' in t, 'lit: fill')
check('scaleEffect' not in t and 'scaleEffect' not in s, 'drawn target never grows past what receives the drop')
check('reduce ? false : on' in t, 'Reduce Motion: no bounce')

for key in ['shelfTarget', 'shelfIdle', 'dropOnShelf', 'shortcutIdle', 'dropToShortcut', 'dropShortcut']:
    line = re.search(r'"%s": \[(.*?)\],' % key, src)
    check(line is not None and all('"%s":' % lang in line.group(1) for lang in ['en', 'pt', 'es']), 'copy in en/pt/es: ' + key)

sys.exit(1 if failures else 0)
