import SwiftUI

enum Theme {
    static let accent = Color(red: 0.545, green: 0.486, blue: 0.941) // #8B7CF0

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.090, green: 0.075, blue: 0.125)  // deep purple
            : Color(red: 0.953, green: 0.941, blue: 0.980)  // #F3F0FA
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.141, green: 0.118, blue: 0.200)
            : Color.white
    }

    static func muted(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.663, green: 0.627, blue: 0.749)
            : Color(red: 0.494, green: 0.471, blue: 0.565)
    }

    static func highlight(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.243, green: 0.208, blue: 0.373)
            : Color(red: 0.910, green: 0.886, blue: 0.980)
    }

    static let cardRadius: CGFloat = 24
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: s).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

struct CardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .background(Theme.card(scheme))
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}

extension View {
    func cardStyle() -> some View { modifier(CardModifier()) }
}

enum Money {
    static func format(cents: Int, showSign: Bool = false, isIncome: Bool = false) -> String {
        let sign = showSign ? (isIncome ? "+" : "-") : (cents < 0 ? "-" : "")
        let absCents = abs(cents)
        let yuan = absCents / 100
        let fen = absCents % 100
        let yuanStr = grouped(yuan)
        if fen == 0 {
            return "\(sign)¥\(yuanStr)"
        }
        return String(format: "%@¥%@.%02d", sign, yuanStr, fen)
    }

    static func grouped(_ n: Int) -> String {
        let s = String(n)
        var out = ""
        var count = 0
        for ch in s.reversed() {
            if count == 3 {
                out = "," + out
                count = 0
            }
            out = String(ch) + out
            count += 1
        }
        return out
    }

    /// "35.5" -> 3550
    static func parseCents(_ text: String) -> Int? {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard let v = Double(t), v > 0 else { return nil }
        return Int((v * 100).rounded())
    }

    static func text(cents: Int) -> String {
        let yuan = cents / 100
        let fen = cents % 100
        if fen == 0 { return String(yuan) }
        if fen % 10 == 0 { return "\(yuan).\(fen / 10)" }
        return String(format: "%d.%02d", yuan, fen)
    }
}

enum DateFmt {
    static let cal = Calendar.current

    static func dayTitle(_ date: Date) -> String {
        if cal.isDateInToday(date) { return "今天" }
        if cal.isDateInYesterday(date) { return "昨天" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: date)
    }

    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func monthLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f.string(from: date)
    }

    static func monthRange(_ date: Date) -> (start: Date, end: Date) {
        let start = cal.date(from: cal.dateComponents([.year, .month], from: date)) ?? date
        let end = cal.date(byAdding: .month, value: 1, to: start) ?? date
        return (start, end)
    }
}
