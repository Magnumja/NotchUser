#!/usr/bin/env python3
"""Production navigation model, locale copy and deep-link destinations; no app services started."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
s=(root/'SettingsView.swift').read_text()
model=s.split('final class SettingsModel:',1)[1].split('struct SettingsSidebarRow',1)[0]
subtitles=s.split('extension SettingsModel.Pane {',1)[1]
copy=(root/'SettingsComponents.swift').read_text().split('/// One look',1)[0]
tabs=(root/'NusySettings.swift').read_text().split('/// A destination',1)[0]
code='''import SwiftUI
import AppKit
final class Settings { static let shared=Settings();var resolved="pt" }
func L(_ key:String)->String { key }
'''+copy+'\nfinal class SettingsModel:'+model+'\nextension SettingsModel.Pane {'+subtitles+'\n'+tabs+r'''
func check(_ value:Bool,_ label:String) { if !value { fatalError(label) } }
let cases=SettingsModel.Pane.allCases
check(cases.count == 7,"all existing destinations plus a dedicated Nusy pane")
check(SettingsModel.Pane(rawValue:"nusy") == .nusy,"direct URL destination")
check(SettingsModel.Pane(rawValue:"appearance") == .appearance,"old appearance URL remains valid")
check(SettingsModel.Pane(rawValue:"unknown") == nil,"unknown route fails safely")
check(SettingsModel.personalization + SettingsModel.integrations == cases,"sidebar groups preserve every pane once")
for locale in ["pt","en","es"] {
 Settings.shared.resolved=locale
 for pane in cases {
  check(!pane.title.isEmpty && !pane.subtitle.isEmpty,"every destination has localized context")
  check(NSImage(systemSymbolName:pane.icon,accessibilityDescription:nil) != nil,"native navigation icon exists")
 }
 for tab in NusySettingsTab.allCases { check(!tab.title.isEmpty,"Nusy tabs have names") }
}
check(NusySettingsTab(rawValue:"listening") == .listening,"hearing deep link")
SettingsModel.shared.pane = .nusy;SettingsModel.shared.nusyTab = .listening
check(SettingsModel.shared.pane == .nusy && SettingsModel.shared.nusyTab == .listening,"window opens on the requested destination and stays there")
check(UserDefaults.standard.string(forKey:"settingsPane") == "nusy","the section used last is remembered")
Settings.shared.resolved="pt"
check(SettingsHit.find("bateria").contains { $0.pane == .nusy && $0.tab == .listening },"search finds an option by what it's about")
check(SettingsHit.find("MICROFONE").contains { $0.pane == .permissions } && SettingsHit.find("rotinas").first?.tab == .services,"search ignores case and goes to the tab")
check(SettingsHit.find("zzz").isEmpty && SettingsHit.find("  ").isEmpty,"nothing found is nothing")
check(Set(SettingsHit.all.map(\.id)).count == SettingsHit.all.count,"each result once")
print("PASS: seven settings destinations, legacy/deep links, sidebar coverage and localized Nusy tabs")
'''
with tempfile.TemporaryDirectory(prefix='notch-settings-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'tests'
 subprocess.run(['swiftc','-swift-version','5',str(p),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
