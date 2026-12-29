import Foundation

/// A number as people write it: "1.500,50", "1,500.50", "1,5", "1000".
enum NusyNumber {
    /// "1.000" alone is a thousand where the comma marks the decimals, and one where the dot does.
    static var commaDecimal = Locale.current.decimalSeparator == ","
    static func read(_ text: String) -> Double? {
        let dots = text.filter { $0 == "." }.count, commas = text.filter { $0 == "," }.count
        var decimal: Character?
        if dots > 0, commas > 0 { decimal = text.lastIndex(of: ".")! > text.lastIndex(of: ",")! ? "." : "," }
        else if dots + commas == 1 {
            let mark: Character = dots == 1 ? "." : ","
            let grouped = text.range(of: #"^-?[1-9]\d{0,2}[.,]\d{3}$"#, options: .regularExpression) != nil
            if !grouped || (mark == ",") == commaDecimal { decimal = mark }
        }
        let parts = decimal.map { text.split(separator: $0, omittingEmptySubsequences: false).map(String.init) } ?? [text]
        guard parts.count <= 2 else { return nil }
        var whole = parts[0]
        if whole.contains(where: { $0 == "." || $0 == "," }) {
            // Thousands come in threes, or it isn't a number.
            guard whole.range(of: #"^-?\d{1,3}(?:(?:\.\d{3})+|(?:,\d{3})+)$"#, options: .regularExpression) != nil else { return nil }
            whole.removeAll { $0 == "." || $0 == "," }
        }
        return Double(parts.count == 2 ? whole + "." + parts[1] : whole).flatMap { $0.isFinite ? $0 : nil }
    }
}

struct NusyConversion {
    struct Unit {
        let dimension: String
        let scale: Double
        var offset: Double = 0
        let symbol: String
    }
    let value: Double
    let from: Unit
    let to: Unit
    enum Problem: Error { case incompatible, invalid }
    var result: Result<Double, Problem> {
        guard from.dimension == to.dimension else { return .failure(.incompatible) }
        // Canonical temperature is Celsius; other dimensions use SI units.
        let result = (value * from.scale + from.offset - to.offset) / to.scale
        guard result.isFinite else { return .failure(.invalid) }
        return .success(result)
    }
    static func parse(_ input: String) -> Self? {
        let text = input.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        let number = #"(-?\d+(?:[.,]\d+)*|uma?|one|an?)"#, verb = #"(?:converter|converte|converta|transformar|transforma|quanto e|convertir|convierte|cuanto es|convert)\s+"#
        func groups(_ pattern: String) -> [String]? {
            let regex = try! NSRegularExpression(pattern: pattern)
            guard let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
        func made(_ value: String, _ from: String, _ to: String) -> Self? {
            guard let v = (value.contains(where: \.isLetter) ? 1 : NusyNumber.read(value)), let f = unit(from), let t = unit(to) else { return nil }
            return Self(value: v, from: f, to: t)
        }
        if let g = groups("^" + verb + number + #"\s*(.+?)\s+(?:para|em|to|in|a)\s+(.+)$"#) { return made(g[0], g[1], g[2]) }
        // Without a verb, only when both are the same kind of thing: "3 dias em Recife" isn't a conversion.
        let plain = groups("^" + number + #"\s*(.+?)\s+(?:para|em|to|in|sao quantos|sao quantas)\s+(.+)$"#).flatMap { made($0[0], $0[1], $0[2]) }
            ?? groups(#"^(?:quant[oa]s|how many|cuant[oa]s)\s+(.+?)\s+(?:tem|ha em|cabem em|sao|are in|in|tiene|hay en)\s+"# + number + #"\s*(.+)$"#).flatMap { made($0[1], $0[2], $0[0]) }
        guard let plain, plain.from.dimension == plain.to.dimension else { return nil }
        return plain
    }
    private static func unit(_ name: String) -> Unit? {
        let name = name.replacingOccurrences(of: #"^(?:graus?\s+|grados?\s+|degrees?\s+)"#, with: "", options: .regularExpression)
        switch name {
        case "km", "quilometro", "quilometros", "kilometros", "kilometers": return Unit(dimension: "length", scale: 1000, symbol: "km")
        case "m", "metro", "metros", "meters": return Unit(dimension: "length", scale: 1, symbol: "m")
        case "cm", "centimetro", "centimetros": return Unit(dimension: "length", scale: 0.01, symbol: "cm")
        case "milha", "milhas", "mile", "miles": return Unit(dimension: "length", scale: 1609.344, symbol: "mi")
        case "kg", "quilo", "quilos", "quilograma", "quilogramas", "kilogramos": return Unit(dimension: "mass", scale: 1, symbol: "kg")
        case "g", "grama", "gramas", "gramos": return Unit(dimension: "mass", scale: 0.001, symbol: "g")
        case "libra", "libras", "lb", "pounds": return Unit(dimension: "mass", scale: 0.45359237, symbol: "lb")
        case "mm", "milimetro", "milimetros", "millimeters": return Unit(dimension: "length", scale: 0.001, symbol: "mm")
        case "polegada", "polegadas", "pol", "inch", "inches", "pulgada", "pulgadas": return Unit(dimension: "length", scale: 0.0254, symbol: "in")
        case "pe", "pes", "ft", "foot", "feet", "pie", "pies": return Unit(dimension: "length", scale: 0.3048, symbol: "ft")
        case "mg", "miligrama", "miligramas", "milligrams": return Unit(dimension: "mass", scale: 0.000001, symbol: "mg")
        case "tonelada", "toneladas", "tons": return Unit(dimension: "mass", scale: 1000, symbol: "t")
        case "onca", "oncas", "oz", "ounce", "ounces": return Unit(dimension: "mass", scale: 0.028349523125, symbol: "oz")
        case "litro", "litros", "l", "liter", "liters": return Unit(dimension: "volume", scale: 1, symbol: "L")
        case "ml", "mililitro", "mililitros", "milliliters": return Unit(dimension: "volume", scale: 0.001, symbol: "mL")
        // As the Mac counts them: a thousand each.
        case "kb", "kilobytes": return Unit(dimension: "data", scale: 1e3, symbol: "KB")
        case "mb", "mega", "megas", "megabytes": return Unit(dimension: "data", scale: 1e6, symbol: "MB")
        case "gb", "giga", "gigas", "gigabytes": return Unit(dimension: "data", scale: 1e9, symbol: "GB")
        case "tb", "tera", "teras", "terabytes": return Unit(dimension: "data", scale: 1e12, symbol: "TB")
        case "km/h", "kmh", "quilometros por hora": return Unit(dimension: "speed", scale: 1 / 3.6, symbol: "km/h")
        case "m/s", "metros por segundo": return Unit(dimension: "speed", scale: 1, symbol: "m/s")
        case "mph", "milhas por hora", "miles per hour": return Unit(dimension: "speed", scale: 0.44704, symbol: "mph")
        case "dia", "dias", "day", "days": return Unit(dimension: "time", scale: 86400, symbol: "d")
        case "semana", "semanas", "week", "weeks": return Unit(dimension: "time", scale: 604800, symbol: "sem")
        case "kelvin", "k": return Unit(dimension: "temperature", scale: 1, offset: -273.15, symbol: "K")
        case "hora", "horas", "h", "hours": return Unit(dimension: "time", scale: 3600, symbol: "h")
        case "minuto", "minutos", "min", "minutes": return Unit(dimension: "time", scale: 60, symbol: "min")
        case "segundo", "segundos", "s", "seconds": return Unit(dimension: "time", scale: 1, symbol: "s")
        case "celsius", "°c", "c": return Unit(dimension: "temperature", scale: 1, symbol: "°C")
        case "fahrenheit", "°f", "f": return Unit(dimension: "temperature", scale: 5 / 9, offset: -32 * 5 / 9, symbol: "°F")
        default: return nil
        }
    }
}
