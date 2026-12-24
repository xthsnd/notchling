// Run: mkdir -p /tmp/qp && cp Tests/quickparse.swift /tmp/qp/main.swift && swiftc -o /tmp/qp/run Sources/Notchling/QuickParse.swift /tmp/qp/main.swift && /tmp/qp/run
import Foundation
var bad = 0
func eq<T: Equatable>(_ a: T, _ b: T, _ n: String) { if a != b { bad += 1; print("FAIL \(n): got \(a), want \(b)") } }
func m(_ s: String, _ c: Bool = false) -> String { QuickParse.math(s, decimalComma: c).map(QuickParse.format) ?? "nil" }
func u(_ s: String) -> String { QuickParse.unit(s, decimalComma: false).map { "\(QuickParse.format($0.result)) \($0.to)" } ?? "nil" }
func c(_ s: String) -> String { QuickParse.currency(s, home: "HUF", decimalComma: false).map { "\(QuickParse.format($0.amount)) \($0.from)>\($0.to)" } ?? "nil" }
eq(m("2+2*3"), "8", "prec"); eq(m("12*(3+4)^2"), "588", "pow"); eq(m("100+20%"), "120", "pct"); eq(m("15% of 80"), "12", "pctof")
eq(m("-3^2"), "-9", "neg"); eq(m("2^-1"), "0.5", "negexp"); eq(m("1,5*2", true), "3", "comma"); eq(m("1,000*2"), "2000", "thou")
eq(m("3 x 4"), "12", "x"); eq(m("0.1+0.2"), "0.3", "float"); eq(m("1/0"), "nil", "div0"); eq(m("42"), "nil", "plain"); eq(m("2+"), "nil", "part"); eq(m("2+2="), "4", "eq")
eq(u("5 ft in m"), "1.524 m", "ft"); eq(u("5ft"), "1.524 m", "ftdef"); eq(u("100 f to c"), "37.7778 °C", "f"); eq(u("10 kg lb"), "22.0462 lb", "kg")
eq(u("10 in in cm"), "25.4 cm", "in"); eq(u("90 km/h to mph"), "55.9234 mph", "kmh"); eq(u("5 kg in m"), "nil", "kind"); eq(u("20 usd in eur"), "nil", "cur"); eq(u("-40 c"), "-40 °F", "m40")
eq(c("20 usd in eur"), "20 USD>EUR", "usd"); eq(c("$20"), "20 USD>HUF", "sym"); eq(c("5000 huf"), "5000 HUF>EUR", "home"); eq(c("5 ft"), "nil", "ft money"); eq(c("5000 ft in eur"), "5000 HUF>EUR", "ft2"); eq(c("20 apples"), "nil", "none")
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
let now = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00 UTC
func t(_ s: String) -> String { QuickParse.time(s, now: now, calendar: cal).map { "\(Int($0.date.timeIntervalSince(now) / 60))|\($0.rest)" } ?? "nil" }
eq(t("20m call mom"), "20|call mom", "20m"); eq(t("to call mom in 20 min"), "20|call mom", "in20"); eq(t("1h 30m pizza"), "90|pizza", "1h30")
eq(t("20 perc múlva kávé"), "20|kávé", "hu"); eq(t("2 óra múlva hívás"), "120|hívás", "hu2"); eq(t("18:30 dinner"), "630|dinner", "1830"); eq(t("dinner at 6pm"), "600|dinner", "6pm")
eq(t("7:00 gym"), "1380|gym", "past"); eq(t("tomorrow 9:00 gym"), "1500|gym", "tom"); eq(t("holnap 9:00-kor edzés"), "1500|edzés", "holnap"); eq(t("buy 3 melons"), "nil", "melons"); eq(t("25:00 x"), "nil", "bad")
eq(QuickParse.command("remind me 20m tea")!.1, "20m tea", "cmd"); eq(QuickParse.command("todo: milk")!.1, "milk", "todo"); eq(QuickParse.command("notebook") == nil, true, "nb")
eq(QuickParse.link("github.com/a")?.absoluteString, "https://github.com/a", "url"); eq(QuickParse.link("3.5") == nil, true, "num")
print(bad == 0 ? "ALL OK" : "\(bad) failed"); exit(bad == 0 ? 0 : 1)
