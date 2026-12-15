import SwiftUI

/// Apple-Native Bento 设计 tokens（见 BENTO_UI_DESIGN_SPEC.md）
enum Theme {
    /// 钴蓝主强调色
    static let accent = Color(hex: "#2563EB")
    static let income = Color(hex: "#10B981")
    static let expense = Color(hex: "#EF4444")
    static let warning = Color(hex: "#D97706")

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#0F172A") : Color(hex: "#F3F5F8")
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#1E293B") : Color.white
    }

    static func muted(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#94A3B8") : Color(hex: "#64748B")
    }

    /// 胶囊选中态 / 筛选高亮 / 浅蓝按钮底
    static func highlight(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#1E3A8A").opacity(0.45) : Color(hex: "#EFF6FF")
    }

    static func incomeSoft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#34D399").opacity(0.16) : Color(hex: "#ECFDF5")
    }

    static func warningSoft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#FBBF24").opacity(0.16) : Color(hex: "#FEF3C7")
    }

    static func divider(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#334155") : Color(hex: "#F1F5F9")
    }

    /// 进度条 / 柱状图轨道底色
    static func track(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#334155") : Color(hex: "#E2E8F0")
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
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.30 : 0.04), radius: 16, x: 0, y: 4)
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

    /// 概览最近动态副标题用的短日期：今天 / 昨天 / M月d日
    static func shortDay(_ date: Date) -> String {
        if cal.isDateInToday(date) { return "今天" }
        if cal.isDateInYesterday(date) { return "昨天" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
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

    static func monthShort(_ date: Date) -> String {
        "\(cal.component(.month, from: date))月"
    }

    static func monthRange(_ date: Date) -> (start: Date, end: Date) {
        let start = cal.date(from: cal.dateComponents([.year, .month], from: date)) ?? date
        let end = cal.date(byAdding: .month, value: 1, to: start) ?? date
        return (start, end)
    }

    static func isCurrentMonth(_ date: Date) -> Bool {
        cal.isDate(date, equalTo: Date(), toGranularity: .month)
    }
}
