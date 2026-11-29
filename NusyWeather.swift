import Foundation

/// Only an explicitly supplied city is sent to Open-Meteo. No automatic location or speech upload.
enum NusyWeather {
    enum Problem: Error { case cityNotFound, ambiguous([String]), invalidData, unavailable }
    private static let states = ["ac":"acre", "al":"alagoas", "ap":"amapa", "am":"amazonas", "ba":"bahia", "ce":"ceara", "df":"distrito federal", "es":"espirito santo", "go":"goias", "ma":"maranhao", "mt":"mato grosso", "ms":"mato grosso do sul", "mg":"minas gerais", "pa":"para", "pb":"paraiba", "pr":"parana", "pe":"pernambuco", "pi":"piaui", "rj":"rio de janeiro", "rn":"rio grande do norte", "rs":"rio grande do sul", "ro":"rondonia", "rr":"roraima", "sc":"santa catarina", "sp":"sao paulo", "se":"sergipe", "to":"tocantins"]
    struct Place: Decodable {
        let name: String
        let admin1: String?
        let country: String?
        let country_code: String?
        let latitude: Double
        let longitude: Double
        var label: String { [name, admin1, country_code ?? country].compactMap { $0 }.joined(separator: ", ") }
    }
    struct Day {
        let date: String
        let minimum: Double?
        let maximum: Double?
        let rainChance: Double?
    }
    struct Report {
        let place: Place
        let timezone: String
        let currentTemperature: Double?
        let currentTime: String?
        let days: [Day]
        let fetchedAt: Date
    }
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
    static func locationParts(_ query: String) -> [String] {
        let separated = query.replacingOccurrences(of: #"\s+[-–—]\s+"#, with: ",", options: .regularExpression)
            .replacingOccurrences(of: "/", with: ",")
        let parts = separated.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard parts.count == 1 else { return parts }
        let words = parts[0].split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard let last = words.last, words.count > 1 else { return parts }
        if fold(last) == "br", words.count > 2, states[fold(words[words.count - 2])] != nil {
            return [words.dropLast(2).joined(separator: " "), words[words.count - 2], last]
        }
        if states[fold(last)] != nil { return [words.dropLast().joined(separator: " "), last] }
        if ["brasil", "brazil"].contains(fold(last)) { return [words.dropLast().joined(separator: " "), "BR"] }
        return parts
    }
    static func geocodingURL(_ city: String, language: String) -> URL {
        var url = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        url.queryItems = [.init(name: "name", value: city), .init(name: "count", value: "10"), .init(name: "language", value: ["pt", "en", "es"].contains(language) ? language : "en"), .init(name: "format", value: "json")]
        return url.url!
    }
    static func forecastURL(_ place: Place) -> URL {
        var url = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        url.queryItems = [.init(name: "latitude", value: String(place.latitude)), .init(name: "longitude", value: String(place.longitude)), .init(name: "current", value: "temperature_2m"), .init(name: "daily", value: "temperature_2m_min,temperature_2m_max,precipitation_probability_max"), .init(name: "timezone", value: "auto"), .init(name: "forecast_days", value: "16")]
        return url.url!
    }
    static func selectPlace(from data: Data, query: String) throws -> Place {
        struct Response: Decodable { let results: [Place]? }
        let response = try JSONDecoder().decode(Response.self, from: data)
        let parts = locationParts(query).map(fold)
        guard let name = parts.first else { throw Problem.cityNotFound }
        var candidates = (response.results ?? []).filter { $0.latitude.isFinite && $0.longitude.isFinite && abs($0.latitude) <= 90 && abs($0.longitude) <= 180 }
        let exact = candidates.filter { fold($0.name) == name }
        if !exact.isEmpty { candidates = exact }
        candidates = candidates.filter { place in
            let labels = [place.admin1, place.country, place.country_code].compactMap { $0.map(fold) }
            let countries = ["brasil": "br", "brazil": "br", "estados unidos": "us", "eua": "us", "usa": "us", "portugal": "pt", "espanha": "es", "espana": "es"]
            return parts.dropFirst().allSatisfy { qualifier in labels.contains(qualifier) || labels.contains(states[qualifier] ?? "") || labels.contains(countries[qualifier] ?? "") }
        }
        var seen = Set<String>()
        candidates = candidates.filter { seen.insert("\($0.latitude),\($0.longitude)").inserted }
        guard let first = candidates.first else { throw Problem.cityNotFound }
        guard candidates.count == 1 else { throw Problem.ambiguous(Array(candidates.prefix(3).map(\.label))) }
        return first
    }
    /// Which of the report's days were asked about. Days are the place's own, so a weekday is read from its date.
    static func indices(_ day: NusyEverydayIntent.Weather.Day, in days: [Day]) -> [Int] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let week = days.map { d in date(d.date).map { calendar.component(.weekday, from: $0) } ?? 0 }
        func all(_ r: Range<Int>) -> [Int] { r.filter(days.indices.contains) }
        switch day {
        case .today: return all(0..<1)
        case .tomorrow: return all(1..<2)
        case .ahead(let n): return all(n..<(n + 1))
        case .days(let n): return all(0..<n)
        case .weekday(let w, let next):
            guard let first = week.indices.first(where: { week[$0] == w && (!next || $0 > 0) }) else { return [] }
            return [first]
        case .weekend:
            // On a Sunday, what's left of it.
            if week.first == 1 { return all(0..<1) }
            guard let saturday = week.firstIndex(of: 7) else { return [] }
            return all(saturday..<(saturday + 2))
        case .nextWeek:
            guard let monday = week.indices.first(where: { week[$0] == 2 && $0 > 0 }) else { return [] }
            return all(monday..<(monday + 7))
        }
    }
    static func date(_ text: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: text)
    }
    static func isCurrent(_ report: Report, at now: Date) -> Bool {
        guard report.days.count >= 2, let zone = TimeZone(identifier: report.timezone) else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar; formatter.timeZone = zone; formatter.dateFormat = "yyyy-MM-dd"
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return false }
        return report.days[0].date == formatter.string(from: now) && report.days[1].date == formatter.string(from: tomorrow)
    }
    static func decode(_ data: Data, place: Place, now: Date = Date()) throws -> Report {
        struct Response: Decodable {
            struct Current: Decodable { let temperature_2m: Double?; let time: String? }
            struct Daily: Decodable {
                let time: [String]
                let temperature_2m_min: [Double?]?
                let temperature_2m_max: [Double?]?
                let precipitation_probability_max: [Double?]?
            }
            let timezone: String
            let current: Current?
            let daily: Daily
        }
        let value = try JSONDecoder().decode(Response.self, from: data)
        guard value.daily.time.count >= 2, TimeZone(identifier: value.timezone) != nil else { throw Problem.invalidData }
        func item(_ values: [Double?]?, _ index: Int) -> Double? {
            guard let values, values.indices.contains(index), let value = values[index], value.isFinite else { return nil }
            return value
        }
        let days = value.daily.time.prefix(16).enumerated().map { i, date in
            Day(date: date, minimum: item(value.daily.temperature_2m_min, i), maximum: item(value.daily.temperature_2m_max, i), rainChance: item(value.daily.precipitation_probability_max, i).flatMap { (0...100).contains($0) ? $0 : nil })
        }
        let current = value.current?.time?.hasPrefix(days[0].date) == true ? value.current?.temperature_2m : nil
        let report = Report(place: place, timezone: value.timezone, currentTemperature: current, currentTime: value.current?.time, days: days, fetchedAt: now)
        guard isCurrent(report, at: now) else { throw Problem.invalidData }
        return report
    }
}

actor NusyWeatherService {
    static let shared = NusyWeatherService()
    private var cache: [String: NusyWeather.Report] = [:]
    private let load: (URL) async throws -> Data
    init(load: @escaping (URL) async throws -> Data = NusyWeatherService.loadURL) { self.load = load }
    func forecast(city: String, language: String) async throws -> NusyWeather.Report {
        let key = city.lowercased() + "|" + language
        if let cached = cache[key], (0..<600).contains(Date().timeIntervalSince(cached.fetchedAt)), NusyWeather.isCurrent(cached, at: Date()) { return cached }
        guard !city.isEmpty, city.count <= 120 else { throw NusyWeather.Problem.cityNotFound }
        let name = NusyWeather.locationParts(city).first ?? ""
        let geo = try await load(NusyWeather.geocodingURL(name, language: language))
        try Task.checkCancellation()
        let place = try NusyWeather.selectPlace(from: geo, query: city)
        let data = try await load(NusyWeather.forecastURL(place))
        try Task.checkCancellation()
        let report = try NusyWeather.decode(data, place: place)
        if cache.count >= 16 { cache.removeAll() }
        cache[key] = report
        return report
    }
    static func loadURL(_ url: URL) async throws -> Data {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        configuration.httpShouldSetCookies = false
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count <= 1_000_000 else { throw NusyWeather.Problem.unavailable }
        return data
    }
}
