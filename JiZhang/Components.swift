import SwiftUI
import SwiftData

/// Bento 流水行：40x40 分类首字徽章 + 备注主标题 + 副标题 + 右侧金额
struct TransactionRow: View {
    let txn: Transaction
    let colorHex: String
    /// 概览页副标题带日期（今天 · 餐饮 · 22:38），流水页不带（餐饮 · 22:38）
    var showDate: Bool = false
    /// 流水页支出金额红色，概览页深色
    var expenseRed: Bool = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 12) {
            Text(badgeChar)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(hex: colorHex))
                .frame(width: 40, height: 40)
                .background(Color(hex: colorHex).opacity(scheme == .dark ? 0.22 : 0.15))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if txn.isRecurring {
                        Text("重复")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.highlight(scheme))
                            .foregroundStyle(Theme.accent)
                            .clipShape(Capsule())
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.muted(scheme))
                    .lineLimit(1)
            }
            Spacer()
            Text(Money.format(cents: txn.amountCents, showSign: true, isIncome: txn.isIncome))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(amountColor)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private var amountColor: Color {
        if txn.isIncome { return Theme.income }
        return expenseRed ? Theme.expense : Color.primary
    }

    private var title: String {
        txn.note.isEmpty ? txn.categoryName : txn.note
    }

    private var badgeChar: String {
        switch txn.categoryName {
        case "工资": return "薪"
        case "基金定投": return "定"
        default: return String(txn.categoryName.prefix(1))
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if showDate { parts.append(DateFmt.shortDay(txn.date)) }
        if !txn.note.isEmpty { parts.append(txn.categoryName) }
        parts.append(DateFmt.time(txn.date))
        return parts.joined(separator: " · ")
    }
}

struct EmptyHint: View {
    let text: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.muted(scheme))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .cardStyle()
    }
}

/// 顶部月份切换胶囊：12月 ▾，菜单选最近 12 个月
struct MonthCapsule: View {
    @Binding var selectedMonth: Date
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Menu {
            ForEach(0..<12, id: \.self) { offset in
                let d = monthDate(offset: offset)
                Button {
                    selectedMonth = d
                } label: {
                    if DateFmt.isCurrentMonth(d) && offset == 0 {
                        Label("本月（\(DateFmt.monthLabel(d))）", systemImage: "checkmark")
                    } else if Calendar.current.isDate(d, equalTo: selectedMonth, toGranularity: .month) {
                        Label(DateFmt.monthLabel(d), systemImage: "checkmark")
                    } else {
                        Text(DateFmt.monthLabel(d))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(DateFmt.monthShort(selectedMonth))
                    .font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.card(scheme))
            .foregroundStyle(Color.primary)
            .clipShape(Capsule())
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.30 : 0.04), radius: 10, x: 0, y: 3)
        }
    }

    private func monthDate(offset: Int) -> Date {
        let cal = Calendar.current
        let base = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        return cal.date(byAdding: .month, value: -offset, to: base) ?? base
    }
}

/// 页面大标题行：标题 + 可选月份胶囊，右侧自定义按钮
struct PageHeader<Trailing: View>: View {
    let title: String
    var selectedMonth: Binding<Date>? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 34, weight: .bold))
            if let selectedMonth {
                MonthCapsule(selectedMonth: selectedMonth)
            }
            Spacer()
            trailing()
        }
    }
}
