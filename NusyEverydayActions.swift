import AppKit

enum NusyEverydayActions {
    private static var pending: Task<Void, Never>?
    private static var generation = UUID()
    /// The last forecast asked for, so "e amanhã?" means the same of another day. Only for three minutes.
    private static var last: (query: NusyEverydayIntent.Weather, at: Date)?
    /// When the last forecast was asked, so a follow-up goes to whichever was asked last.
    static var askedAt: Date? { last?.at }
    static func following(_ text: String) -> NusyEverydayIntent.Weather? {
        guard let last, Date().timeIntervalSince(last.at) < 180 else { return nil }
        return NusyEverydayIntent.follow(text, after: last.query)
    }
    static func command(for intent: NusyEverydayIntent) -> NotchCommand {
        switch intent {
        case .greeting: return answer("everydayGreeting", icon: "hand.wave")
        case .identity: return answer("everydayIdentity", icon: "sparkle")
        case .callingName: return answer("everydayCalling", icon: "waveform")
        case .goodbye: return answer("everydayGoodbye", icon: "moon.stars")
        case .rememberCity(let city):
            return NotchCommand(title: L("weatherSaveCommand"), icon: "mappin", answers: true) {
                Settings.shared.nusyWeatherCity = city
                return .init(icon: "mappin", title: L("weatherSaved", city), detail: L("weatherCityHint"), ok: true)
            }
        case .weather(let query):
            let city = (query.city ?? Settings.shared.nusyWeatherCity).trimmingCharacters(in: .whitespacesAndNewlines)
            return NotchCommand(title: L("weatherCommand"), icon: "cloud.sun", answers: true, completionIsDeferred: !city.isEmpty) {
                guard !city.isEmpty else {
                    return .init(icon: "mappin", title: L("weatherNeedCity"), detail: L("weatherNeedCityHint"), ok: false)
                }
                return begin(query, city: city)
            }
        }
    }
    private static func answer(_ key: String, icon: String) -> NotchCommand {
        NotchCommand(title: L("everydayCommand"), icon: icon, answers: true) {
            .init(icon: icon, title: L(key), detail: nil, ok: true)
        }
    }
    private static func begin(_ query: NusyEverydayIntent.Weather, city: String) -> NotchState.Toast {
        last = (query, Date())
        pending?.cancel()
        generation = UUID()
        let id = generation
        let starting = L("weatherLoading", city)
        let language = Settings.shared.resolved
        // Bind to this command's actual presentation; replaced replies must never reappear.
        DispatchQueue.main.async {
            guard id == generation, NusyBubble.shared.isPresented, NusyBubble.shared.displayedText == starting else { return }
            let ticket = NusyBubble.shared.presentationToken
            NusyBrain.shared.express(.thinking)
            pending = Task { @MainActor in
                let toast: NotchState.Toast
                do {
                    let report = try await NusyWeatherService.shared.forecast(city: city, language: language)
                    toast = result(query, report: report)
                } catch is CancellationError { return }
                catch NusyWeather.Problem.ambiguous(let places) {
                    toast = .init(icon: "mappin", title: L("weatherAmbiguous"), detail: places.joined(separator: "\n") + "\n" + L("weatherCityHint"), ok: false)
                } catch NusyWeather.Problem.cityNotFound {
                    toast = .init(icon: "mappin", title: L("weatherCityMissing", city), detail: L("weatherCityHint"), ok: false)
                } catch {
                    toast = .init(icon: "cloud.slash", title: L("weatherUnavailable"), detail: L("weatherTryLater"), ok: false)
                }
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard id == generation, NusyBubble.shared.isPresented, ticket == NusyBubble.shared.presentationToken else { return }
                    let text = toast.detail.map { toast.title + "\n" + $0 } ?? toast.title
                    NusyBubble.shared.done(text, linger: NusyBubble.reading(text), expression: toast.ok ? .answering : .confused)
                    pending = nil
                }
            }
        }
        return .init(icon: "cloud.sun", title: starting, detail: nil, ok: true)
    }
    static func result(_ query: NusyEverydayIntent.Weather, report: NusyWeather.Report) -> NotchState.Toast {
        let chosen = NusyWeather.indices(query.day, in: report.days)
        guard let first = chosen.first else {
            return .init(icon: "cloud.slash", title: L("weatherTooFar"), detail: nil, ok: false)
        }
        if chosen.count > 1 { return several(query, report: report, chosen) }
        let day = report.days[first]
        var lines: [String] = []
        if first == 0, query.kind != .rain, let temperature = report.currentTemperature {
            lines.append(L("weatherNow", NusyCalculator.formatted(temperature)))
        }
        if query.kind != .rain {
            if let low = day.minimum, let high = day.maximum {
                lines.append(L("weatherRange", NusyCalculator.formatted(low), NusyCalculator.formatted(high)))
            } else { lines.append(L("weatherTemperatureMissing")) }
        }
        if let rain = day.rainChance {
            lines.append(L("weatherRain", NusyCalculator.formatted(rain)))
        } else { lines.append(L("weatherRainMissing")) }
        let formatter = DateFormatter()
        formatter.timeStyle = .short; formatter.dateStyle = .none
        formatter.timeZone = TimeZone(identifier: report.timezone)
        formatter.locale = Locale(identifier: Settings.shared.resolved)
        lines.append(L("weatherSource", formatter.string(from: report.fetchedAt)))
        let usable = query.kind == .rain ? day.rainChance != nil
            : (first == 0 && report.currentTemperature != nil) || (day.minimum != nil && day.maximum != nil)
        return .init(icon: query.kind == .rain ? "cloud.rain" : "thermometer.sun",
                     title: first == 0 ? L("weatherToday", report.place.label) : first == 1 ? L("weatherTomorrow", report.place.label) : L("weatherDay", named(day.date, long: true), report.place.label),
                     detail: lines.joined(separator: "\n"), ok: usable)
    }
    private static func named(_ date: String, long: Bool = false) -> String {
        guard let d = NusyWeather.date(date) else { return date }
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: ["pt": "pt_BR", "es": "es", "en": "en_US"][Settings.shared.resolved] ?? "en_US")
        f.setLocalizedDateFormatFromTemplate(long ? "EEEEdMMM" : "EEEd")
        return f.string(from: d)
    }
    /// A line for each day, and first what one would want to know.
    private static func several(_ query: NusyEverydayIntent.Weather, report: NusyWeather.Report, _ chosen: [Int]) -> NotchState.Toast {
        let days = chosen.map { report.days[$0] }
        var lines: [String] = []
        let rainy = days.filter { ($0.rainChance ?? 0) >= 50 }
        if days.contains(where: { $0.rainChance != nil }) {
            lines.append(rainy.isEmpty ? L("weatherWeekDry") : rainy.count == days.count ? L("weatherWeekAllRain") : L("weatherWeekRain", rainy.map { named($0.date) }.joined(separator: ", ")))
        }
        for d in days.prefix(7) {
            let rain = d.rainChance.map { NusyCalculator.formatted($0) + "%" }
            let heat = d.minimum.flatMap { low in d.maximum.map { "\(Int(low.rounded()))–\(Int($0.rounded())) °C" } }
            lines.append("• " + named(d.date) + ": " + (query.kind == .rain ? (rain ?? "—") : [heat, rain.map { L("weatherWeekChance", $0) }].compactMap { $0 }.joined(separator: " · ")))
        }
        let time = DateFormatter()
        time.timeStyle = .short; time.dateStyle = .none; time.timeZone = TimeZone(identifier: report.timezone); time.locale = Locale(identifier: Settings.shared.resolved)
        lines.append(L("weatherSource", time.string(from: report.fetchedAt)))
        let title: String
        switch query.day {
        case .weekend: title = L("weatherWeekend", report.place.label)
        case .nextWeek: title = L("weatherNextWeek", report.place.label)
        default: title = L("weatherWeek", min(days.count, 7), report.place.label)
        }
        return .init(icon: query.kind == .rain ? "cloud.rain" : "calendar", title: title, detail: lines.joined(separator: "\n"), ok: true)
    }
}
