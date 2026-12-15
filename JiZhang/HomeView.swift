import SwiftUI
import SwiftData

/// Tab 1 概览：本月已花 Bento 主卡 + 收支对比/今日已花双列卡 + 最近动态
struct HomeView: View {
    @Binding var selectedTab: Int
    @Environment(\.colorScheme) private var scheme
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query private var categories: [Category]
    @Query private var settingsList: [AppSettings]

    @State private var selectedMonth: Date = Date()
    @State private var editingTxn: Transaction? = nil
    @State private var showEntry: Bool = false
    @State private var quickCategory: String? = nil
    @State private var anomalyRefresh: Int = 0

    private var monthTxns: [Transaction] {
        let (start, end) = DateFmt.monthRange(selectedMonth)
        return transactions.filter { $0.date >= start && $0.date < end }
    }
    private var monthExpense: Int { monthTxns.filter { !$0.isIncome }.reduce(0) { $0 + $1.amountCents } }
    private var monthIncome: Int { monthTxns.filter { $0.isIncome }.reduce(0) { $0 + $1.amountCents } }
    private var monthBalance: Int { monthIncome - monthExpense }
    private var threshold: Int { settingsList.first?.anomalyThresholdCents ?? 100_000 }
    private var anomalies: [Store.Anomaly] {
        _ = anomalyRefresh
        return Store.anomalies(transactions: transactions, thresholdCents: threshold)
    }

    private var todayTxns: [Transaction] {
        transactions.filter { Calendar.current.isDateInToday($0.date) && !$0.isIncome }
    }
    private var todayExpense: Int { todayTxns.reduce(0) { $0 + $1.amountCents } }

    /// 日均支出（分）：当月按已过天数，历史月按整月天数
    private var dailyAverage: Int {
        let cal = Calendar.current
        let days: Int
        if DateFmt.isCurrentMonth(selectedMonth) {
            days = max(cal.component(.day, from: Date()), 1)
        } else {
            days = cal.range(of: .day, in: .month, for: selectedMonth)?.count ?? 30
        }
        return monthExpense / max(days, 1)
    }

    /// 近 7 日每日支出（分），以今天或所选月月末为终点
    private var last7Days: [Int] {
        let cal = Calendar.current
        let (_, monthEnd) = DateFmt.monthRange(selectedMonth)
        let endDay = min(cal.startOfDay(for: Date()), cal.date(byAdding: .day, value: -1, to: monthEnd) ?? Date())
        return (0..<7).reversed().map { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: endDay) else { return 0 }
            return transactions
                .filter { !$0.isIncome && cal.isDate($0.date, inSameDayAs: day) }
                .reduce(0) { $0 + $1.amountCents }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                PageHeader(title: "概览", selectedMonth: $selectedMonth) {
                    Button {
                        showEntry = true
                    } label: {
                        Label("识图记账", systemImage: "viewfinder")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Theme.highlight(scheme))
                            .foregroundStyle(Theme.accent)
                            .clipShape(Capsule())
                    }
                }

                // 异常提醒（紧凑琥珀条）
                ForEach(anomalies) { anomaly in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.warning)
                        Text(anomaly.message)
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            Store.dismissAnomaly(id: anomaly.id)
                            anomalyRefresh += 1
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.muted(scheme))
                        }
                    }
                    .padding(16)
                    .background(Theme.warningSoft(scheme))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                }

                heroCard

                HStack(alignment: .top, spacing: 12) {
                    compareCard
                    todayCard
                }

                recentCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 110)
        }
        .background(Theme.background(scheme))
        .sheet(item: $editingTxn) { txn in
            EntrySheet(editing: txn)
        }
        .sheet(isPresented: $showEntry) {
            EntrySheet()
        }
        .sheet(item: quickCategoryBinding) { box in
            EntrySheet(defaultCategory: box.name)
        }
    }

    private var quickCategoryBinding: Binding<QuickCategoryBox?> {
        Binding(
            get: { quickCategory.map { QuickCategoryBox(name: $0) } },
            set: { quickCategory = $0?.name }
        )
    }

    // MARK: - Bento 主卡

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(DateFmt.isCurrentMonth(selectedMonth) ? "本月已花" : "\(DateFmt.monthShort(selectedMonth))已花")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted(scheme))
                Spacer()
                Text("日均 \(Money.format(cents: dailyAverage)) · 节奏平稳")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.incomeSoft(scheme))
                    .foregroundStyle(Theme.income)
                    .clipShape(Capsule())
            }
            Text(Money.format(cents: monthExpense))
                .font(.system(size: 36, weight: .bold))
                .monospacedDigit()

            Divider().overlay(Theme.divider(scheme))

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    sparkline
                    Text("近 7 日消费波动")
                        .font(.caption)
                        .foregroundStyle(Theme.muted(scheme))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(DateFmt.isCurrentMonth(selectedMonth) ? "本月结余" : "\(DateFmt.monthShort(selectedMonth))结余")
                        .font(.caption)
                        .foregroundStyle(Theme.muted(scheme))
                    Text(Money.format(cents: monthBalance, showSign: true, isIncome: monthBalance >= 0))
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(monthBalance >= 0 ? Theme.income : Theme.expense)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .cardStyle()
    }

    private var sparkline: some View {
        let values = last7Days
        let maxValue = max(values.max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                Capsule()
                    .fill(value == 0 ? Theme.track(scheme) : Theme.accent.opacity(0.35 + 0.65 * Double(value) / Double(maxValue)))
                    .frame(width: 10, height: value == 0 ? 8 : max(10, 44 * CGFloat(value) / CGFloat(maxValue)))
            }
        }
        .frame(height: 44, alignment: .bottom)
    }

    // MARK: - 双列小卡

    private var compareCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("收支对比")
                .font(.subheadline)
                .foregroundStyle(Theme.muted(scheme))
            HStack(spacing: 6) {
                Circle().fill(Theme.income).frame(width: 8, height: 8)
                Text("收入").font(.subheadline)
                Spacer()
                Text(Money.format(cents: monthIncome))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.income)
            }
            HStack(spacing: 6) {
                Circle().fill(Theme.expense).frame(width: 8, height: 8)
                Text("支出").font(.subheadline)
                Spacer()
                Text(Money.format(cents: monthExpense))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            GeometryReader { geo in
                let total = max(monthIncome + monthExpense, 1)
                HStack(spacing: 0) {
                    Capsule().fill(Theme.income)
                        .frame(width: geo.size.width * CGFloat(monthIncome) / CGFloat(total))
                    Capsule().fill(Theme.accent)
                        .frame(width: geo.size.width * CGFloat(monthExpense) / CGFloat(total))
                }
            }
            .frame(height: 7)
            .background(Theme.track(scheme))
            .clipShape(Capsule())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .cardStyle()
    }

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("今日已花")
                .font(.subheadline)
                .foregroundStyle(Theme.muted(scheme))
            Text(Money.format(cents: todayExpense))
                .font(.system(size: 26, weight: .bold))
                .monospacedDigit()
            Text(todaySummary)
                .font(.caption)
                .foregroundStyle(Theme.muted(scheme))
            HStack(spacing: 8) {
                quickChip("餐饮")
                quickChip("交通")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .cardStyle()
    }

    private var todaySummary: String {
        if todayTxns.isEmpty { return "今天还没记账" }
        let topCategory = Dictionary(grouping: todayTxns, by: { $0.categoryName })
            .max(by: { $0.value.count < $1.value.count })?.key ?? ""
        return "共 \(todayTxns.count) 笔\(topCategory)"
    }

    private func quickChip(_ name: String) -> some View {
        Button {
            quickCategory = name
        } label: {
            Text("+ \(name)")
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.background(scheme))
                .foregroundStyle(Color.primary)
                .clipShape(Capsule())
        }
    }

    // MARK: - 最近动态

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("最近动态")
                    .font(.headline)
                Spacer()
                Button {
                    selectedTab = 1
                } label: {
                    Text("全部流水 ›")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.bottom, 6)
            if monthTxns.isEmpty {
                Text("这个月还没记过账。点右下角的 + 记一笔，或用识图记账截一张付款图入账。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted(scheme))
                    .padding(.vertical, 8)
            } else {
                let recent = Array(monthTxns.prefix(5))
                ForEach(recent) { txn in
                    Button {
                        editingTxn = txn
                    } label: {
                        TransactionRow(txn: txn, colorHex: colorHex(for: txn), showDate: true)
                    }
                    .buttonStyle(.plain)
                    if txn.id != recent.last?.id {
                        Divider().overlay(Theme.divider(scheme))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .cardStyle()
    }

    private func colorHex(for txn: Transaction) -> String {
        categories.first(where: { $0.name == txn.categoryName && $0.isIncome == txn.isIncome })?.colorHex ?? "#9AA0A6"
    }
}

struct QuickCategoryBox: Identifiable {
    var id: String { name }
    let name: String
}
