import Foundation

/// Pure text parsing for the quick bar (no UI). `desktop/src/lib/quickparse.ts` mirrors this file.
enum QuickParse {
    // MARK: Numbers

    /// "1 200,5", "1,200.5", "3.14". `decimalComma`: a single comma is always a decimal separator.
    static func number(_ raw: String, decimalComma: Bool) -> Double? {
        var s = raw.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00A0}", with: "")
        if s.contains(",") && s.contains(".") {
            s = s.replacingOccurrences(of: ",", with: "")
        } else if !decimalComma, s.range(of: #"^\d{1,3}(,\d{3})+$"#, options: .regularExpression) != nil {
            s = s.replacingOccurrences(of: ",", with: "")
        } else {
            s = s.replacingOccurrences(of: ",", with: ".")
        }
        return Double(s)
    }

    static func format(_ v: Double) -> String {
        guard v.isFinite else { return "–" }
        if v != 0, abs(v) < 0.0001 || abs(v) >= 1e15 { return String(format: "%.6g", v) }
        let digits = abs(v) >= 1000 ? 2 : (abs(v) >= 1 ? 4 : 6)
        var s = String(format: "%.\(digits)f", v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s == "-0" ? "0" : s
    }

    // MARK: Math

    /// Evaluates `12*(3+4)^2`, `100+20%`, `15% of 80`. Nil unless it is a full expression with an operator.
    static func math(_ input: String, decimalComma: Bool) -> Double? {
        var s = input.lowercased().trimmingCharacters(in: .whitespaces)
        if s.hasSuffix("=") { s.removeLast() }
        s = s.replacingOccurrences(of: #"%\s*(of|-a|-a a|-a az)\s+"#, with: "%*", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=[\d)\s])x(?=[\d(\s])"#, with: "*", options: .regularExpression)
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "**", with: "^")
        guard s.range(of: #"^[\d\s.,+\-*/^%()]+$"#, options: .regularExpression) != nil,
              s.range(of: #"\d.*[+\-*/^%]"#, options: .regularExpression) != nil else { return nil }
        var p = MathParser(chars: Array(s.filter { $0 != " " }), decimalComma: decimalComma)
        guard let v = p.expression(), p.pos == p.chars.count, v.isFinite else { return nil }
        return v
    }

    private struct MathParser {
        let chars: [Character]
        let decimalComma: Bool
        var pos = 0
        var depth = 0

        private var peek: Character? { pos < chars.count ? chars[pos] : nil }
        private mutating func eat(_ c: Character) -> Bool {
            if peek == c { pos += 1; return true }
            return false
        }

        mutating func expression() -> Double? {
            guard var left = term()?.value else { return nil }
            while let op = peek, op == "+" || op == "-" {
                pos += 1
                guard let right = term() else { return nil }
                // "100 + 20%" means 20% of 100, like on a pocket calculator.
                let r = right.percent ? left * right.value : right.value
                left = op == "+" ? left + r : left - r
            }
            return left
        }

        private mutating func term() -> (value: Double, percent: Bool)? {
            guard var left = unary() else { return nil }
            while let op = peek, op == "*" || op == "/" {
                pos += 1
                guard let right = unary() else { return nil }
                left = (op == "*" ? left.value * right.value : left.value / right.value, false)
            }
            return left
        }

        private mutating func unary() -> (value: Double, percent: Bool)? {
            depth += 1
            defer { depth -= 1 }
            guard depth < 100 else { return nil }
            if eat("-") { return unary().map { (-$0.value, $0.percent) } }
            if eat("+") { return unary() }
            guard var base = atom() else { return nil }
            if eat("^") {
                guard let e = unary() else { return nil }
                base = pow(base, e.value)
            }
            if eat("%") { return (base / 100, true) }
            return (base, false)
        }

        private mutating func atom() -> Double? {
            if eat("(") {
                guard let v = expression(), eat(")") else { return nil }
                return v
            }
            let start = pos
            while let c = peek, c.isNumber || c == "." || c == "," { pos += 1 }
            guard pos > start else { return nil }
            return QuickParse.number(String(chars[start..<pos]), decimalComma: decimalComma)
        }
    }

    // MARK: Units

    struct Conversion: Equatable { let value: Double; let from: String; let result: Double; let to: String }

    private static let units: [(names: [String], kind: String, factor: Double, symbol: String)] = [
        (["mm"], "len", 0.001, "mm"), (["cm"], "len", 0.01, "cm"), (["m", "meter", "meters", "méter"], "len", 1, "m"),
        (["km"], "len", 1000, "km"), (["in", "inch", "inches", "\"", "hüvelyk"], "len", 0.0254, "in"),
        (["ft", "feet", "foot", "láb"], "len", 0.3048, "ft"), (["yd", "yard", "yards"], "len", 0.9144, "yd"),
        (["mi", "mile", "miles", "mérföld"], "len", 1609.344, "mi"),
        (["g", "gram", "grams"], "mass", 1, "g"), (["dkg", "dag", "deka"], "mass", 10, "dkg"),
        (["kg", "kilo", "kilos"], "mass", 1000, "kg"), (["t", "ton", "tons", "tonna"], "mass", 1_000_000, "t"),
        (["lb", "lbs", "pound", "pounds", "font"], "mass", 453.59237, "lb"), (["oz", "uncia"], "mass", 28.349523125, "oz"),
        (["ml"], "vol", 0.001, "ml"), (["cl"], "vol", 0.01, "cl"), (["dl"], "vol", 0.1, "dl"),
        (["l", "liter", "liters", "litre"], "vol", 1, "l"), (["gal", "gallon", "gallons"], "vol", 3.785411784, "gal"),
        (["cup", "cups", "csésze"], "vol", 0.2365882365, "cup"), (["tbsp", "ek"], "vol", 0.01478676478, "tbsp"),
        (["tsp", "tk"], "vol", 0.00492892159, "tsp"), (["pt", "pint"], "vol", 0.473176473, "pt"),
        (["km/h", "kmh", "kph"], "speed", 1 / 3.6, "km/h"), (["mph"], "speed", 0.44704, "mph"),
        (["m/s"], "speed", 1, "m/s"), (["kn", "knot", "knots", "csomó"], "speed", 0.514444, "kn"),
        (["kb"], "data", 1e3, "kB"), (["mb"], "data", 1e6, "MB"), (["gb"], "data", 1e9, "GB"), (["tb"], "data", 1e12, "TB"),
        (["kib"], "data", 1024, "KiB"), (["mib"], "data", 1_048_576, "MiB"), (["gib"], "data", 1_073_741_824, "GiB"),
        (["m2", "m²", "sqm"], "area", 1, "m²"), (["ft2", "ft²", "sqft"], "area", 0.09290304, "ft²"),
        (["ha", "hectare", "hektár"], "area", 10_000, "ha"), (["acre", "acres"], "area", 4046.8564224, "acre"),
        (["km2", "km²"], "area", 1e6, "km²"),
        (["s", "sec", "seconds"], "time", 1, "s"), (["min", "mins", "minutes", "perc"], "time", 60, "min"),
        (["h", "hour", "hours", "óra"], "time", 3600, "h"), (["day", "days", "nap"], "time", 86400, "day"),
        (["week", "weeks", "hét"], "time", 604_800, "week"),
        (["c", "°c", "celsius"], "temp", 0, "°C"), (["f", "°f", "fahrenheit"], "temp", 0, "°F"), (["k", "kelvin"], "temp", 0, "K"),
    ]

    private static let defaults: [String: String] = [
        "in": "cm", "ft": "m", "yd": "m", "mi": "km", "cm": "in", "m": "ft", "km": "mi",
        "lb": "kg", "oz": "g", "kg": "lb", "g": "oz", "dkg": "g", "gal": "l", "cup": "ml", "tbsp": "ml", "tsp": "ml", "pt": "ml", "l": "gal",
        "mph": "km/h", "km/h": "mph", "°F": "°C", "°C": "°F", "kn": "km/h", "ft²": "m²", "m²": "ft²", "acre": "ha", "ha": "acre",
        "TB": "GB", "GB": "MB", "h": "min", "day": "h", "week": "day",
    ]

    private static func split(_ input: String, decimalComma: Bool) -> (Double, String, String?)? {
        let pattern = #"^\s*(-?\d[\d\s.,]*?)\s*([^\d\s.,]\S*)(?:\s+(?:in|to|as|ban|ben|=|->|→)\s+(\S+)|\s*(?:=|->|→)\s*(\S+)|\s+(\S+))?\s*$"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)) else { return nil }
        func g(_ i: Int) -> String? { Range(m.range(at: i), in: input).map { String(input[$0]) } }
        guard let n = g(1).flatMap({ number($0, decimalComma: decimalComma) }), let from = g(2) else { return nil }
        return (n, from.lowercased(), (g(3) ?? g(4) ?? g(5))?.lowercased())
    }

    static func unit(_ input: String, decimalComma: Bool) -> Conversion? {
        guard let (n, fromName, toName) = split(input, decimalComma: decimalComma),
              let from = units.first(where: { $0.names.contains(fromName) }) else { return nil }
        let wanted = toName ?? defaults[from.symbol]?.lowercased()
        guard let wanted, let to = units.first(where: { $0.names.contains(wanted) || $0.symbol.lowercased() == wanted }),
              to.kind == from.kind, to.symbol != from.symbol else { return nil }
        let result: Double
        if from.kind == "temp" {
            let c = from.symbol == "°F" ? (n - 32) / 1.8 : (from.symbol == "K" ? n - 273.15 : n)
            result = to.symbol == "°F" ? c * 1.8 + 32 : (to.symbol == "K" ? c + 273.15 : c)
        } else {
            result = n * from.factor / to.factor
        }
        return Conversion(value: n, from: from.symbol, result: result, to: to.symbol)
    }

    // MARK: Currency

    static let currencies: Set<String> = [
        "AUD", "BRL", "CAD", "CHF", "CNY", "CZK", "DKK", "EUR", "GBP", "HKD", "HUF", "IDR", "ILS", "INR", "ISK", "JPY",
        "KRW", "MXN", "MYR", "NOK", "NZD", "PHP", "PLN", "RON", "SEK", "SGD", "THB", "TRY", "USD", "ZAR",
    ]
    private static let currencyAliases = [
        "$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "ft": "HUF", "forint": "HUF", "euro": "EUR", "euró": "EUR",
        "dollar": "USD", "dollars": "USD", "dollár": "USD", "font": "GBP", "zł": "PLN", "lej": "RON",
    ]

    private static func currencyCode(_ s: String) -> String? {
        if let a = currencyAliases[s.lowercased()] { return a }
        let up = s.uppercased()
        return currencies.contains(up) ? up : nil
    }

    static func currency(_ input: String, home: String, decimalComma: Bool) -> (amount: Double, from: String, to: String)? {
        // "$20" → "20 $"
        let s = input.replacingOccurrences(of: #"^\s*([$€£¥])\s*([\d.,\s]*\d)"#, with: "$2 $1", options: .regularExpression)
        guard let (n, a, b) = split(s, decimalComma: decimalComma), let from = currencyCode(a) else { return nil }
        if let b {
            guard let to = currencyCode(b), to != from else { return nil }
            return (n, from, to)
        }
        // A bare "5 ft" or "3 font" is a length or weight, not money.
        if a == "ft" || a == "font" { return nil }
        return (n, from, from == home ? (home == "EUR" ? "USD" : "EUR") : home)
    }

    // MARK: Times

    /// Finds "20m", "1h 30m", "2 óra múlva", "18:30", "6pm", "tomorrow 9:00" and returns the rest of the text.
    static func time(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> (date: Date, rest: String)? {
        let hour = "(?:hours?|hrs?|h|óra|ora)", minute = "(?:minutes?|mins?|min|m|perc)"
        let after = #"(?:\s*(?:múlva|mulva))?(?![\p{L}\d])"#, before = #"(?<![\p{L}\d:.,])(?:in\s+)?"#
        func match(_ pattern: String) -> ([String?], Range<String.Index>)? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let m = re.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
                  let whole = Range(m.range, in: input) else { return nil }
            return ((0..<m.numberOfRanges).map { Range(m.range(at: $0), in: input).map { String(input[$0]) } }, whole)
        }
        func rest(_ r: Range<String.Index>) -> String {
            var s = input
            s.replaceSubrange(r, with: " ")
            s = s.replacingOccurrences(of: #"(?i)(?<!\p{L})(tomorrow|holnap)(?!\p{L})"#, with: " ", options: .regularExpression)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return s.replacingOccurrences(of: #"(?i)^(to|that|hogy)\s+"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,:-"))
        }
        func num(_ s: String?) -> Double { s.flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) } ?? 0 }

        if let (g, r) = match(before + #"(\d+(?:[.,]\d+)?)\s*"# + hour + #"(?:\s*(\d+)\s*"# + minute + ")?" + after) {
            let secs = num(g[1]) * 3600 + num(g[2]) * 60
            guard secs > 0, secs <= 366 * 86400 else { return nil }
            return (now.addingTimeInterval(secs), rest(r))
        }
        if let (g, r) = match(before + #"(\d+(?:[.,]\d+)?)\s*"# + minute + after) {
            let secs = num(g[1]) * 60
            guard secs > 0, secs <= 366 * 86400 else { return nil }
            return (now.addingTimeInterval(secs), rest(r))
        }
        let clock = match(#"(?<![\p{L}\d:.,])(?:at\s+)?(\d{1,2}):(\d{2})\s*(am|pm)?(?:-?kor)?(?![\p{L}\d])"#)
            ?? match(#"(?<![\p{L}\d:.,])(?:at\s+)?(\d{1,2})()\s*(am|pm)(?![\p{L}\d])"#)
        guard let (g, r) = clock, var h = g[1].flatMap({ Int($0) }) else { return nil }
        let m = Int(g[2] ?? "") ?? 0
        if let ap = g[3]?.lowercased() {
            guard (1...12).contains(h) else { return nil }
            h = h % 12 + (ap == "pm" ? 12 : 0)
        }
        guard h < 24, m < 60, var date = calendar.date(bySettingHour: h, minute: m, second: 0, of: now) else { return nil }
        let tomorrow = input.range(of: #"(?i)(?<!\p{L})(tomorrow|holnap)(?!\p{L})"#, options: .regularExpression) != nil
        if tomorrow || date <= now { date = calendar.date(byAdding: .day, value: 1, to: date) ?? date }
        return (date, rest(r))
    }

    // MARK: Commands

    enum Command: Equatable { case timer, remind, task, note, qr }

    static func command(_ input: String) -> (Command, String)? {
        let table: [(Command, String)] = [
            (.timer, "timer|időzítő|idozito"), (.remind, "remind me|remind|reminder|emlékeztess|emlekeztess|emlékeztető"),
            (.task, "todo|task|feladat|teendő"), (.note, "note|jegyzet"), (.qr, "qr"),
        ]
        for (c, words) in table {
            if let r = input.range(of: "(?i)^\\s*(\(words))(\\s+|:\\s*|$)", options: .regularExpression) {
                return (c, String(input[r.upperBound...]).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }

    static func link(_ input: String) -> URL? {
        let s = input.trimmingCharacters(in: .whitespaces)
        if s.range(of: #"^https?://\S+$"#, options: [.regularExpression, .caseInsensitive]) != nil { return URL(string: s) }
        if s.range(of: #"^([a-z0-9-]+\.)+[a-z]{2,}(/\S*)?$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return URL(string: "https://" + s)
        }
        return nil
    }
}
