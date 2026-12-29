#!/usr/bin/env python3
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
source = (root / 'main.swift').read_text()
command = source.split('struct NotchCommand {',1)[1].split('/// Reads plain sentences',1)[0]
code = r'''import AppKit
func L(_ key: String, _ args: CVarArg...) -> String { key + args.map { String(describing: $0) }.joined(separator: ",") }
enum NotchState { struct Toast { let icon: String; let title: String; let detail: String?; let ok: Bool } }
final class Settings { static let shared = Settings(); var nusyWeatherCity = ""; var resolved = "pt" }
final class NusyBrain { static let shared = NusyBrain(); func express(_ expression: NusyExpression) {} }
final class NusyBubble { static func reading(_ text: String) -> TimeInterval { 3 };
 static let shared = NusyBubble(); var isPresented = true; var displayedText = ""; var presentationToken = UUID()
 func done(_ text: String, linger: Double, expression: NusyExpression) {}
}
struct NotchCommand {
''' + command + r'''
func check(_ yes: Bool, _ label: String) { if !yes { fatalError(label) } }
let identity = NusyEverydayActions.command(for: .identity)
check(identity.answers && identity.run()?.title == "everydayIdentity", "name is a local answer")
let noCity = NusyEverydayActions.command(for: .weather(.init(day: .tomorrow, kind: .rain, city: nil)))
check(!noCity.completionIsDeferred && noCity.run()?.title == "weatherNeedCity", "missing city asks instead of guessing or networking")
_ = NusyEverydayActions.command(for: .rememberCity("São Paulo, SP, BR")).run()
check(Settings.shared.nusyWeatherCity == "São Paulo, SP, BR", "explicit city preference is remembered")
let configured = NusyEverydayActions.command(for: .weather(.init(day: .tomorrow, kind: .rain, city: nil)))
check(configured.completionIsDeferred, "weather is asynchronous")
let place = NusyWeather.Place(name: "São Paulo", admin1: "São Paulo", country: "Brazil", country_code: "BR", latitude: -23.55, longitude: -46.63)
let report = NusyWeather.Report(place: place, timezone: "America/Sao_Paulo", currentTemperature: 28.2, currentTime: nil, days: [.init(date: "2026-11-18", minimum: 20, maximum: 31, rainChance: 10), .init(date: "2026-11-19", minimum: 21, maximum: 32, rainChance: 75)], fetchedAt: Date())
let rain = NusyEverydayActions.result(.init(day: .tomorrow, kind: .rain, city: nil), report: report)
check(rain.detail?.contains("weatherRain75") == true && rain.detail?.contains("weatherNow") == false, "tomorrow rain does not claim current temperature or certainty")
let temperature = NusyEverydayActions.result(.init(day: .today, kind: .temperature, city: nil), report: report)
check(temperature.detail?.contains("weatherNow28,2") == true || temperature.detail?.contains("weatherNow28.2") == true, "today includes current reading")
print("PASS: social answers, explicit city preference, no-city prompt and forecast phrasing")
'''
with tempfile.TemporaryDirectory(prefix='nusy-everyday-actions-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code)
    exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc','-swift-version','5',*[str(root / f) for f in ['NusyEverydayIntent.swift','NusyEverydayActions.swift','NusyWeather.swift','NusyCalculator.swift', 'NusyUtilities.swift','NusyExpression.swift']],str(p),'-o',str(exe)],check=True)
    subprocess.run([str(exe)],check=True)
