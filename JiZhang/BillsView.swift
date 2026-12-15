import SwiftUI
import SwiftData

/// Tab 3 洞察：净结余/异常监控 KPI + 支出结构环形图 + 近 6 个月趋势 + CSV 导出
struct BillsView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.modelContext) private var context
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query private var categories: [Category]
    @Query private var settingsList: [AppSettings]

    @State private var csvURL: URL? = nil
    @State private var showThresholdSheet: Bool = false
    @State private var thresholdText: String = ""

    private var monthTxns: [Transaction] {
        let (start, end) = DateFmt.monthRange(Date())
        return transactions.filter { $0.date >= start && $0.date < end }
    }
    private var monthExpense: Int { monthTxns.filter { !$0.isIncome }.reduce(0) { $0 + $1.amountCents } }
    private var monthIncome: Int { monthTxns.filter { $0.isIncome }.reduce(0) { $0 + $1.amountCents } }
    private var monthBalance: Int { monthIncome - monthExpense }
    private var threshold: Int { settingsList.first?.anomalyThresholdCents ?? 100_000 }
    private var overThresholdCount: Int {
        monthTxns.filter { !$0.isIncome && $0.amountCents > threshold }.count
    }

    private var categoryBreakdown: [(name: String, cents: Int, hex: String)] {
        var dict: [String: Int] = [:]
        for t in monthTxns where !t.isIncome {
            dict[t.categoryName, default: 0] += t.amountCents
        }
        return dict.map { (name: $0.key, cents: $0.value, hex: colorHex(name: $0.key)) }
            .sorted { $0.cents > $1.cents }
    }

    private var lastSixMonths: [(date: Date, income: Int, expense: Int)] {
        let cal = Calendar.current
        return (0..<6).reversed().map { offset in
            let d = cal.date(byAdding: .month, value: -offset, to: Date()) ?? Date()
            let (start, end) = DateFmt.monthRange(d)
            let items = transactions.filter { $0.date >= start && $0.date < end }
            return (
                date: start,
                income: items.filter { $0.isIncome }.reduce(0) { $0 + $1.amountCents },
                expense: items.filter { !$0.isIncome }.reduce(0) { $0 + $1.amountCents }
            )
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                PageHeader(title: "洞察") {
                    if let csvURL {
                        ShareLink(item: csvURL) {
                            Label("导出 CSV", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Theme.card(scheme))
                                .foregroundStyle(Color.primary)
                                .clipShape(Capsule())
                                .shadow(color: Color.black.opacity(scheme == .dark ? 0.30 : 0.04), radius: 10, x: 0, y: 3)
                        }
                    }
                }

                HStack(alignment: .top, spacing: 12) {
                    balanceCard
                    anomalyCard
                }

                structureCard

                trendCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 110)
        }
        .background(Theme.background(scheme))
        .sheet(isPresented: $showThresholdSheet) {
            thresholdSheet
        }
        .onAppear {
            csvURL = makeCSV()
        }
        .onChange(of: transactions.count) { _, _ in
            csvURL = makeCSV()
        }
    }

    // MARK: - KPI 双卡

    private var balanceCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("本月净结余")
                .font(.subheadline)
                .foregroundStyle(Theme.muted(scheme))
            Text(Money.format(cents: monthBalance, showSign: true, isIncome: monthBalance >= 0))
                .font(.system(size: 24, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(monthBalance >= 0 ? Theme.accent : Theme.expense)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if monthIncome > 0 {
                Text("储蓄率 \(savingsRateText)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.incomeSoft(scheme))
                    .foregroundStyle(Theme.income)
                    .clipShape(Capsule())
            } else {
                Text("暂无收入数据")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.background(scheme))
                    .foregroundStyle(Theme.muted(scheme))
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .cardStyle()
    }

    private var savingsRateText: String {
        guard monthIncome > 0 else { return "—" }
        return String(format: "%.1f%%", Double(monthBalance) / Double(monthIncome) * 100)
    }

    private var anomalyCard: some View {
        Button {
            thresholdText = Money.text(cents: threshold)
            showThresholdSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text("大额异常监控")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted(scheme))
                Text("\(Money.format(cents: threshold)) 阈值")
                    .font(.system(size: 24, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(overThresholdCount > 0 ? "本月 \(overThresholdCount) 笔超额 ›" : "本月无超额 ›")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.warningSoft(scheme))
                    .foregroundStyle(Theme.warning)
                    .clipShape(Capsule())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .cardStyle()
        }
        .buttonStyle(.plain)
    }

    private var thresholdSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("单笔支出超过阈值时，在概览页提醒。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted(scheme))
                HStack {
                    Text("¥").font(.title2.weight(.bold))
                    TextField("1000", text: $thresholdText)
                        .keyboardType(.decimalPad)
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                }
                .padding(16)
                .cardStyle()
                Spacer()
            }
            .padding(20)
            .background(Theme.background(scheme))
            .navigationTitle("异常阈值")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showThresholdSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveThreshold()
                        showThresholdSheet = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - 支出结构

    private var structureCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("支出结构")
                    .font(.headline)
                Spacer()
                Text("\(DateFmt.monthShort(Date())) · 共 \(monthTxns.filter { !$0.isIncome }.count) 笔")
                    .font(.caption)
                    .foregroundStyle(Theme.muted(scheme))
            }
            if categoryBreakdown.isEmpty {
                Text("本月还没有支出记录。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted(scheme))
            } else {
                HStack(alignment: .center, spacing: 18) {
                    donut
                    VStack(spacing: 12) {
                        ForEach(Array(categoryBreakdown.prefix(6)), id: \.name) { item in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Circle().fill(Color(hex: item.hex)).frame(width: 8, height: 8)
                                    Text(item.name)
                                        .font(.subheadline.weight(.medium))
                                    Spacer()
                                    Text("\(Money.format(cents: item.cents)) · \(percentText(item.cents))")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.muted(scheme))
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.track(scheme))
                                        Capsule()
                                            .fill(Color(hex: item.hex))
                                            .frame(width: max(6, geo.size.width * fraction(item.cents)))
                                    }
                                }
                                .frame(height: 7)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .cardStyle()
    }

    private var donut: some View {
        ZStack {
            ForEach(donutSegments) { seg in
                Circle()
                    .trim(from: seg.start, to: seg.end)
                    .stroke(Color(hex: seg.hex), style: StrokeStyle(lineWidth: 20, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                Text("总支出")
                    .font(.caption)
                    .foregroundStyle(Theme.muted(scheme))
                Text(Money.format(cents: monthExpense))
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 24)
        }
        .frame(width: 118, height: 118)
    }

    private struct DonutSegment: Identifiable {
        let id: String
        let start: CGFloat
        let end: CGFloat
        let hex: String
    }

    private var donutSegments: [DonutSegment] {
        guard monthExpense > 0 else { return [] }
        var cursor: CGFloat = 0
        return categoryBreakdown.map { item in
            let frac = CGFloat(item.cents) / CGFloat(monthExpense)
            let seg = DonutSegment(id: item.name, start: cursor, end: min(cursor + frac, 1), hex: item.hex)
            cursor += frac
            return seg
        }
    }

    // MARK: - 近 6 个月趋势

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("近 6 个月收支趋势")
                    .font(.headline)
                Spacer()
                HStack(spacing: 12) {
                    legendDot(color: Theme.income, text: "收入")
                    legendDot(color: Theme.accent, text: "支出")
                }
            }
            trendChart
            Divider().overlay(Theme.divider(scheme))
            ForEach(lastSixMonths, id: \.date) { row in
                let isCurrent = Calendar.current.isDate(row.date, equalTo: Date(), toGranularity: .month)
                HStack {
                    Text(DateFmt.monthLabel(row.date))
                        .font(.subheadline.weight(isCurrent ? .bold : .regular))
                        .foregroundStyle(isCurrent ? Theme.accent : Color.primary)
                    Spacer()
                    Text("收 \(Money.format(cents: row.income))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted(scheme))
                    Text("支 \(Money.format(cents: row.expense))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted(scheme))
                    Text(Money.format(cents: row.income - row.expense))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .frame(minWidth: 76, alignment: .trailing)
                }
                .padding(.vertical, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .cardStyle()
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
                .font(.caption)
                .foregroundStyle(Theme.muted(scheme))
        }
    }

    private var trendChart: some View {
        let rows = lastSixMonths
        let maxValue = max(rows.map { max($0.income, $0.expense) }.max() ?? 0, 1)
        return VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(rows, id: \.date) { row in
                    HStack(alignment: .bottom, spacing: 4) {
                        bar(cents: row.income, maxValue: maxValue, color: Theme.income)
                        bar(cents: row.expense, maxValue: maxValue, color: Theme.accent)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 130, alignment: .bottom)
            Divider().overlay(Theme.track(scheme))
            HStack(spacing: 0) {
                ForEach(rows, id: \.date) { row in
                    let isCurrent = Calendar.current.isDate(row.date, equalTo: Date(), toGranularity: .month)
                    Text(DateFmt.monthShort(row.date))
                        .font(.caption.weight(isCurrent ? .bold : .regular))
                        .foregroundStyle(isCurrent ? Theme.accent : Theme.muted(scheme))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(isCurrent ? Theme.highlight(scheme) : Color.clear)
                        .clipShape(Capsule())
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func bar(cents: Int, maxValue: Int, color: Color) -> some View {
        Capsule()
            .fill(cents == 0 ? Theme.track(scheme) : color)
            .frame(width: 14, height: cents == 0 ? 4 : max(8, 130 * CGFloat(cents) / CGFloat(maxValue)))
    }

    // MARK: - 工具

    private func fraction(_ cents: Int) -> CGFloat {
        guard monthExpense > 0 else { return 0 }
        return CGFloat(cents) / CGFloat(monthExpense)
    }

    private func percentText(_ cents: Int) -> String {
        guard monthExpense > 0 else { return "0%" }
        let pct = Double(cents) / Double(monthExpense) * 100
        if pct < 1 { return "<1%" }
        return String(format: "%.0f%%", pct)
    }

    private func saveThreshold() {
        guard let cents = Money.parseCents(thresholdText) else { return }
        if let s = settingsList.first {
            s.anomalyThresholdCents = cents
        } else {
            context.insert(AppSettings(anomalyThresholdCents: cents))
        }
        try? context.save()
    }

    private func makeCSV() -> URL? {
        var lines = ["日期,时间,类型,分类,金额(元),备注,重复记账"]
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let tf = DateFormatter()
        tf.dateFormat = "HH:mm"
        for t in transactions.sorted(by: { $0.date < $1.date }) {
            let note = t.note.replacingOccurrences(of: ",", with: "，")
            lines.append([
                df.string(from: t.date),
                tf.string(from: t.date),
                t.isIncome ? "收入" : "支出",
                t.categoryName,
                Money.text(cents: t.amountCents),
                note,
                t.isRecurring ? "是" : "否"
            ].joined(separator: ","))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("记账导出.csv")
        do {
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    private func colorHex(name: String) -> String {
        categories.first(where: { $0.name == name && !$0.isIncome })?.colorHex ?? "#9AA0A6"
    }
}
