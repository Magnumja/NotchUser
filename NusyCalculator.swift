import Foundation

/// Arithmetic (the four operations, powers and square roots), evaluated as numbers and tokens, never as code or a web query.
enum NusyCalculator {
    enum Failure: Error { case invalid, divisionByZero, tooComplex, nonFinite, negativeRoot }
    private enum Token { case number(Double), symbol(Character) }

    static func evaluate(_ input: String) -> Result<Double, Failure> {
        guard input.utf8.count <= 1024, input.count <= 256 else { return .failure(.tooComplex) }
        do {
            var parser = Parser(tokens: try tokenize(input))
            let value = try parser.sum(depth: 0)
            guard parser.index == parser.tokens.count else { throw Failure.invalid }
            guard value.isFinite else { throw Failure.nonFinite }
            return .success(value)
        } catch let failure as Failure { return .failure(failure) }
        catch { return .failure(.invalid) }
    }

    static func formatted(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = .current
        formatter.numberStyle = abs(value) >= 1e12 || (value != 0 && abs(value) < 1e-8) ? .scientific : .decimal
        formatter.usesGroupingSeparator = false
        formatter.usesSignificantDigits = true
        formatter.maximumSignificantDigits = 12
        return formatter.string(from: NSNumber(value: value == 0 ? 0 : value)) ?? String(value)
    }

    private static func tokenize(_ input: String) throws -> [Token] {
        var text = input.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "**", with: "^").replacingOccurrences(of: "²", with: "^2").replacingOccurrences(of: "³", with: "^3")
        // Powers and roots, before "por", "de" and the spoken numbers are read.
        for (pattern, symbol) in [(#"\b(?:elevad[oa] )?ao quadrado\b|\bsquared\b"#, " ^ 2 "), (#"\b(?:elevad[oa] )?ao cubo\b|\bcubed\b"#, " ^ 3 "),
                                  (#"\belevad[oa] (?:a|ao|a potencia(?: de)?)\b|\bto the power of\b|\bto the\b"#, " ^ "),
                                  (#"\b(?:a )?raiz quadrada(?: de)?\b|\b(?:a )?raiz(?: de)?\b|\bsquare root(?: of)?\b|\braiz cuadrada(?: de)?\b"#, " √ ")] {
            text = text.replacingOccurrences(of: pattern, with: symbol, options: .regularExpression)
        }
        text = text.replacingOccurrences(of: #"(?<=\d)\s*x\s*(?=[\d(])"#, with: " * ", options: .regularExpression)
        let phrases = [("por cento", "%"), ("por ciento", "%"), ("percent", "%"), ("multiplicado por", "*"), ("multiplicada por", "*"),
                       ("dividido por", "/"), ("dividida por", "/"), ("dividido", "/"), ("divided by", "/"), ("times", "*"), ("plus", "+"), ("minus", "-"),
                       ("vezes", "*"), ("por", "*"), ("mais", "+"), ("menos", "-"), ("sobre", "/"), ("x", "*")]
        for (word, symbol) in phrases {
            text = text.replacingOccurrences(of: "\\b" + word + "\\b", with: " " + symbol + " ", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: #"%\s*(?:de|of)\b"#, with: "% * ", options: .regularExpression)
        let values: [String: Int] = ["zero": 0, "um": 1, "uma": 1, "dois": 2, "duas": 2, "tres": 3, "quatro": 4,
            "cinco": 5, "seis": 6, "sete": 7, "oito": 8, "nove": 9, "dez": 10, "onze": 11, "doze": 12,
            "treze": 13, "catorze": 14, "quatorze": 14, "quinze": 15, "dezesseis": 16, "dezessete": 17,
            "dezoito": 18, "dezenove": 19, "vinte": 20, "trinta": 30, "quarenta": 40, "cinquenta": 50,
            "sessenta": 60, "setenta": 70, "oitenta": 80, "noventa": 90, "cem": 100, "cento": 100,
            "duzentos": 200, "trezentos": 300, "quatrocentos": 400, "quinhentos": 500, "seiscentos": 600,
            "setecentos": 700, "oitocentos": 800, "novecentos": 900]
        var words = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        // Join spoken tens and hundreds only with an explicit “e”; adjacent numbers stay invalid.
        for base in [20, 100] {
            var joined: [String] = []; var i = 0
            while i < words.count {
                let first = values[words[i]] ?? Int(words[i])
                if let first, first >= base, first < (base == 20 ? 100 : 1000),
                   i + 2 < words.count, words[i + 1] == "e",
                   let last = values[words[i + 2]] ?? Int(words[i + 2]), last >= 0, last < (base == 20 ? 10 : 100) {
                    joined.append(String(first + last)); i += 3
                } else { joined.append(words[i]); i += 1 }
            }
            words = joined
        }
        text = words.map { values[$0].map(String.init) ?? $0 }.joined(separator: " ")
        let chars = Array(text); var i = 0; var tokens: [Token] = []
        while i < chars.count {
            let char = chars[i]
            if char.isWhitespace { i += 1; continue }
            if "+-*/()%^√".contains(char) { tokens.append(.symbol(char)); i += 1 }
            else if char.isASCII && (char.isNumber || char == "." || char == ",") {
                let start = i
                while i < chars.count && chars[i].isASCII && (chars[i].isNumber || chars[i] == "." || chars[i] == ",") { i += 1 }
                guard let value = NusyNumber.read(String(chars[start..<i])) else { throw Failure.invalid }
                tokens.append(.number(value))
            } else { throw Failure.invalid }
            guard tokens.count <= 128 else { throw Failure.tooComplex }
        }
        guard !tokens.isEmpty else { throw Failure.invalid }
        return tokens
    }

    private struct Parser {
        let tokens: [Token]
        var index = 0
        mutating func take(_ symbol: Character) -> Bool {
            guard index < tokens.count, case .symbol(symbol) = tokens[index] else { return false }
            index += 1; return true
        }
        mutating func sum(depth: Int) throws -> Double {
            // "200 menos 15%" takes 15% of the 200, as any calculator does; "10% + 5%" are just added.
            let share = percentAlone() != nil
            var value = try product(depth: depth)
            while true {
                if take("+") { if !share, let p = percentAlone() { value *= 1 + p; index += 2 } else { value += try product(depth: depth) } }
                else if take("-") { if !share, let p = percentAlone() { value *= 1 - p; index += 2 } else { value -= try product(depth: depth) } }
                else { return value }
            }
        }
        /// "15%" next, by itself: not "10% de 50".
        func percentAlone() -> Double? {
            guard index + 1 < tokens.count, case .number(let n) = tokens[index], case .symbol("%") = tokens[index + 1] else { return nil }
            if index + 2 < tokens.count, case .symbol(let next) = tokens[index + 2], "*/^%(√".contains(next) { return nil }
            return n / 100
        }
        mutating func product(depth: Int) throws -> Double {
            var value = try atom(depth: depth)
            while true {
                if take("*") { value *= try atom(depth: depth) }
                else if take("/") {
                    let divisor = try atom(depth: depth)
                    guard divisor != 0 else { throw Failure.divisionByZero }
                    value /= divisor
                } else { return value }
            }
        }
        /// A sign, then a power: "-2^2" is -4, as on paper.
        mutating func atom(depth: Int) throws -> Double {
            guard depth < 16 else { throw Failure.tooComplex }
            if take("+") { return try atom(depth: depth + 1) }
            if take("-") { return -(try atom(depth: depth + 1)) }
            let base = try primary(depth: depth)
            // "2^3^2" is 2^9; the exponent may have its own sign ("2^-1").
            guard take("^") else { return base }
            let power = Foundation.pow(base, try atom(depth: depth + 1))
            guard power.isFinite else { throw Failure.nonFinite }
            return power
        }
        mutating func primary(depth: Int) throws -> Double {
            guard depth < 16 else { throw Failure.tooComplex }
            var value: Double
            if take("√") {
                let negative = take("-")
                value = try primary(depth: depth + 1) * (negative ? -1 : 1)
                guard value >= 0 else { throw Failure.negativeRoot }
                value = value.squareRoot()
            } else if take("(") { value = try sum(depth: depth + 1); guard take(")") else { throw Failure.invalid } }
            else {
                guard index < tokens.count, case .number(let number) = tokens[index] else { throw Failure.invalid }
                index += 1; value = number
            }
            while take("%") { value /= 100 }
            return value
        }
    }
}
