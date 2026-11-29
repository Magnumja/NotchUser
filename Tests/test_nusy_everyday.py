#!/usr/bin/env python3
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
func check(_ yes: Bool, _ name: String) { if !yes { fatalError(name) } }
check(NusyEverydayIntent.parse("Oi!") == .greeting, "simple greeting")
for text in ["oi qual seu nome", "qual é o seu nome?", "quem é você?", "olá, como você se chama?"] {
 check(NusyEverydayIntent.parse(text) == .identity, "identity: " + text)
}
check(NusyEverydayIntent.parse("como posso te chamar?") == .callingName, "calling name")
check(NusyEverydayIntent.parse("oi tudo bem?") == nil, "wellbeing still reaches the measured Mac check")
check(NusyEverydayIntent.parse("qual a temperatura de hoje?") == .weather(.init(day: .today, kind: .temperature, city: nil)), "today temperature")
check(NusyEverydayIntent.parse("vai chover amanhã?") == .weather(.init(day: .tomorrow, kind: .rain, city: nil)), "tomorrow rain")
check(NusyEverydayIntent.parse("vai chover amanhã em Campo Grande, MS?") == .weather(.init(day: .tomorrow, kind: .rain, city: "Campo Grande, MS")), "city accents and qualifiers")
check(NusyEverydayIntent.parse("minha cidade é São Paulo, SP, BR") == .rememberCity("São Paulo, SP, BR"), "city preference")
check(NusyEverydayIntent.parse("qual a temperatura do Mac?") == nil, "computer temperature is not weather")
check(NusyEverydayIntent.parse("não vai chover amanhã?") == nil, "negative statement is not a fabricated forecast")
check(NusyEverydayIntent.parse("pesquisar qual a temperatura de hoje") == nil, "search stays a search")
check(NusyEverydayIntent.parse("vai chover amanhã e abrir Spotify") == nil, "no compound side effects")
check(NusyEverydayIntent.parse("amanhã vai chover?") == .weather(.init(day: .tomorrow, kind: .rain, city: nil)), "day before question")
for text in ["precisa de guarda-chuva hoje?", "levo guarda-chuva hoje?", "do I need an umbrella today?"] {
 check(NusyEverydayIntent.parse(text) == .weather(.init(day: .today, kind: .rain, city: nil)), "umbrella asks about rain: " + text)
}
check(NusyEverydayIntent.parse("será que vai chover amanhã?") == .weather(.init(day: .tomorrow, kind: .rain, city: nil)), "natural question prefix")
let geo = Data(#"{"results":[{"name":"Campo Grande","admin1":"Mato Grosso do Sul","country":"Brazil","country_code":"BR","latitude":-20.44,"longitude":-54.64},{"name":"Campo Grande","admin1":"Alagoas","country":"Brazil","country_code":"BR","latitude":-9.95,"longitude":-36.79}]}"#.utf8)
check(NusyWeather.locationParts("Campo Grande MS") == ["Campo Grande", "MS"], "spoken state abbreviation does not require a comma")
for query in ["Campo Grande, MS - BR", "Campo Grande - MS - BR", "Campo Grande/MS/BR"] {
 check(NusyWeather.locationParts(query) == ["Campo Grande", "MS", "BR"], "common saved city separators: " + query)
 let selected = try NusyWeather.selectPlace(from:geo,query:query)
 check(selected.admin1 == "Mato Grosso do Sul", "saved qualifier resolves the intended city")
}
check(NusyWeather.locationParts("São João-del-Rei - MG - BR") == ["São João-del-Rei", "MG", "BR"], "hyphen within the city name is preserved")
let place = try NusyWeather.selectPlace(from: geo, query: "Campo Grande MS")
check(place.admin1 == "Mato Grosso do Sul", "state qualifier resolves ambiguous cities")
do { _ = try NusyWeather.selectPlace(from: geo, query: "Campo Grande"); fatalError("ambiguous city was guessed") }
catch NusyWeather.Problem.ambiguous(let names) { check(names.count == 2, "ambiguous choices") }
let forecast = Data(#"{"timezone":"America/Campo_Grande","current":{"time":"2026-11-18T12:00","temperature_2m":28.2},"daily":{"time":["2026-11-18","2026-11-19"],"temperature_2m_min":[20,21],"temperature_2m_max":[31,32],"precipitation_probability_max":[10,75]}}"#.utf8)
let fixtureNow = ISO8601DateFormatter().date(from: "2026-11-18T12:00:00Z")!
let report = try NusyWeather.decode(forecast, place: place, now: fixtureNow)
check(report.currentTemperature == 28.2 && report.days[1].rainChance == 75, "current and tomorrow remain distinct")
check(report.days[1].date == "2026-11-19", "provider-local daily date preserved")
check(!NusyWeather.isCurrent(report, at: ISO8601DateFormatter().date(from: "2026-11-19T04:01:00Z")!), "forecast cache expires at the city midnight")
let missing = Data(#"{"timezone":"America/Campo_Grande","daily":{"time":["2026-11-18","2026-11-19"],"temperature_2m_min":[20,null],"temperature_2m_max":[31,32],"precipitation_probability_max":[null,null]}}"#.utf8)
let incomplete = try NusyWeather.decode(missing, place: place, now: fixtureNow)
check(incomplete.currentTemperature == nil && incomplete.days[1].rainChance == nil, "missing is not zero or dry")
check(NusyWeather.geocodingURL("São Paulo", language: "pt").host == "geocoding-api.open-meteo.com", "fixed API host")
check(URLComponents(url: NusyWeather.forecastURL(place), resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "timezone" })?.value == "auto", "local daily boundaries requested")
actor Counter {
 var calls = 0
 func increment() { calls += 1 }
}
let counter = Counter()
let local = TimeZone(identifier: "America/Campo_Grande")!
var calendar = Calendar(identifier: .gregorian); calendar.timeZone = local
let date = DateFormatter(); date.locale = Locale(identifier: "en_US_POSIX"); date.timeZone = local; date.dateFormat = "yyyy-MM-dd"
let dates = [date.string(from: Date()), date.string(from: calendar.date(byAdding: .day, value: 1, to: Date())!)]
let liveFixture = try JSONSerialization.data(withJSONObject: ["timezone":"America/Campo_Grande", "daily":["time":dates,"temperature_2m_min":[20,21],"temperature_2m_max":[30,31],"precipitation_probability_max":[10,75]]])
let service = NusyWeatherService { url in
 await counter.increment()
 return url.host == "geocoding-api.open-meteo.com" ? geo : liveFixture
}
Task {
 do {
  _ = try await service.forecast(city: "Campo Grande, MS", language: "pt")
  _ = try await service.forecast(city: "Campo Grande, MS", language: "pt")
  let calls = await counter.calls
  check(calls == 2, "cache avoids repeated geocoding and forecasts")
  let failing = NusyWeatherService { _ in throw URLError(.notConnectedToInternet) }
  do { _ = try await failing.forecast(city: "Campo Grande, MS", language: "pt"); fatalError("offline request fabricated data") }
  catch is URLError {}
  print("PASS: greetings, identity, weather requests, city ambiguity, local dates, missing data, caching and offline errors")
  exit(0)
 } catch { print("FAIL: async weather fixture: \(error)"); exit(1) }
}
RunLoop.main.run()
'''
with tempfile.TemporaryDirectory(prefix='nusy-everyday-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code)
    exe = Path(tmp) / 'tests'
    subprocess.run(['swiftc','-swift-version','5', str(root / 'NusyEverydayIntent.swift'),str(root / 'NusyWeather.swift'),str(p),'-o',str(exe)], check=True)
    subprocess.run([str(exe)],check=True,timeout=20)
