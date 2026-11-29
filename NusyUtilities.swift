import Foundation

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
        let pattern = #"^(?:converter|converte|converta|transformar|transforma|quanto e|convertir|convierte|cuanto es|convert)\s+(-?\d+(?:[.,]\d+)?)\s+(.+?)\s+(?:para|em|to|in|a)\s+(.+)$"#
        let regex = try! NSRegularExpression(pattern: pattern)
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        let groups = (1...3).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
        guard groups.count == 3, let value = Double(groups[0].replacingOccurrences(of: ",", with: ".")), value.isFinite,
              let from = unit(groups[1]), let to = unit(groups[2]) else { return nil }
        return Self(value: value, from: from, to: to)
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
        case "hora", "horas", "h", "hours": return Unit(dimension: "time", scale: 3600, symbol: "h")
        case "minuto", "minutos", "min", "minutes": return Unit(dimension: "time", scale: 60, symbol: "min")
        case "segundo", "segundos", "s", "seconds": return Unit(dimension: "time", scale: 1, symbol: "s")
        case "celsius", "°c", "c": return Unit(dimension: "temperature", scale: 1, symbol: "°C")
        case "fahrenheit", "°f", "f": return Unit(dimension: "temperature", scale: 5 / 9, offset: -32 * 5 / 9, symbol: "°F")
        default: return nil
        }
    }
}
