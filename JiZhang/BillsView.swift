import SwiftUI
import SwiftData

struct BillsView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.modelContext) private var context
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query private var categories: [Category]
    @Query(sort: \RecurringPlan.createdAt) private var plans: [RecurringPlan]
    @Query private var settingsList: [AppSettings]

    @State private var showNewPlan: Bool = false
    @State private var editingPlan: RecurringPlan? = nil
    @State private var thresholdText: String = ""
    @State private var csvURL: URL? = nil

    private var monthTxns: [Transaction] {
        let (start, end) = DateFmt.monthRange(Date())
        return transactions.filter { $0.date >= start && $0.date < end }
    }
    private var monthExpense: Int { monthTxns.filter { !$0.isIncome }.reduce(0) { $0 + $1.amountCents } }
    private var monthIncome: Int { monthTxns.filter { $0.isIncome }.reduce(0) { $0 + $1.amountCents } }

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
            VStack(spacing: 16) {
                // 本月账单
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(DateFmt.monthLabel(Date()))账单")
                        .font(.headline)
                    HStack {
                        statItem(title: "收入", cents: monthIncome, color: .green)
                        Spacer()
                        statItem(title: "支出", cents: monthExpense, color: .primary)
                        Spacer()
                        statItem(title: "结余", cents: monthIncome - monthExpense, color: Theme.accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .cardStyle()

                // 分类占比
                VStack(alignment: .leading, spacing: 12) {
                    Text("支出分类占比")
                        .font(.headline)
                    if categoryBreakdown.isEmpty {
                        Text("本月还没有支出记录。")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted(scheme))
                    } else {
                        ForEach(categoryBreakdown, id: \.name) { item in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Circle().fill(Color(hex: item.hex)).frame(width: 8, height: 8)
                                    Text(item.name).font(.subheadline)
                                    Spacer()
                                    Text("\(Money.format(cents: item.cents)) · \(percent(item.cents))")
                                        .font(.caption)
                                        .foregroundStyle(Theme.muted(scheme))
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.highlight(scheme))
                                        Capsule()
                                            .fill(Color(hex: item.hex))
                                            .frame(width: geo.size.width * fraction(item.cents))
                                    }
                                }
                                .frame(height: 8)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .cardStyle()

                // 近六个月账单
                VStack(alignment: .leading, spacing: 10) {
                    Text("近六个月账单")
                        .font(.headline)
                    ForEach(lastSixMonths, id: \.date) { row in
                        let isCurrent = Calendar.current.isDate(row.date, equalTo: Date(), toGranularity: .month)
                        HStack {
                            Text(DateFmt.monthLabel(row.date))
                                .font(.subheadline.weight(isCurrent ? .bold : .regular))
                                .foregroundStyle(isCurrent ? Theme.accent : Color.primary)
                            Spacer()
                            Text("收 \(Money.format(cents: row.income))")
                                .font(.caption)
                                .foregroundStyle(Theme.muted(scheme))
                            Text("支 \(Money.format(cents: row.expense))")
                                .font(.caption)
                                .foregroundStyle(Theme.muted(scheme))
                            Text(Money.format(cents: row.income - row.expense))
                                .font(.subheadline.weight(.semibold))
                                .frame(minWidth: 76, alignment: .trailing)
                        }
                        .padding(.vertical, 3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .cardStyle()

                // 重复记账管理
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("重复记账")
                            .font(.headline)
                        Spacer()
                        Button {
                            showNewPlan = true
                        } label: {
                            Label("新建计划", systemImage: "plus")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Theme.highlight(scheme))
                                .foregroundStyle(Theme.accent)
                                .clipShape(Capsule())
                        }
                    }
                    if plans.isEmpty {
                        Text("还没有重复计划。基金定投、房租这类固定支出，建个计划到期自动入账。")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted(scheme))
                    } else {
                        ForEach(plans) { plan in
                            planRow(plan)
                            if plan.id != plans.last?.id {
                                Divider().opacity(0.5)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .cardStyle()

                // 设置 + 导出
                VStack(alignment: .leading, spacing: 14) {
                    Text("设置")
                        .font(.headline)
                    HStack {
                        Text("单笔异常阈值")
                            .font(.subheadline)
                        Spacer()
                        Text("¥").foregroundStyle(Theme.muted(scheme))
                        TextField("1000", text: $thresholdText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                        Button("保存") { saveThreshold() }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.accent)
                    }
                    Divider().opacity(0.5)
                    HStack {
                        Text("导出全部账目")
                            .font(.subheadline)
                        Spacer()
                        if let csvURL {
                            ShareLink(item: csvURL) {
                                Label("导出 CSV", systemImage: "square.and.arrow.up")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .cardStyle()
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(Theme.background(scheme))
        .sheet(isPresented: $showNewPlan) {
            PlanSheet()
        }
        .sheet(item: $editingPlan) { plan in
            PlanSheet(editing: plan)
        }
        .onAppear {
            if thresholdText.isEmpty, let s = settingsList.first {
                thresholdText = Money.text(cents: s.anomalyThresholdCents)
            }
            csvURL = makeCSV()
        }
        .onChange(of: transactions.count) { _, _ in
            csvURL = makeCSV()
        }
    }

    private func statItem(title: String, cents: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Theme.muted(scheme))
            Text(Money.format(cents: cents))
                .font(.headline)
                .foregroundStyle(color)
        }
    }

    private func fraction(_ cents: Int) -> CGFloat {
        guard monthExpense > 0 else { return 0 }
        return CGFloat(cents) / CGFloat(monthExpense)
    }

    private func percent(_ cents: Int) -> String {
        guard monthExpense > 0 else { return "0%" }
        return String(format: "%.1f%%", Double(cents) / Double(monthExpense) * 100)
    }

    private func planRow(_ plan: RecurringPlan) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(plan.name).font(.body.weight(.medium))
                    if plan.paused {
                        badge("已暂停", color: .orange)
                    } else if plan.isFinished {
                        badge("已结束", color: Theme.muted(scheme))
                    }
                }
                Text(planSubtitle(plan))
                    .font(.caption)
                    .foregroundStyle(Theme.muted(scheme))
            }
            Spacer()
            Text(Money.format(cents: plan.amountCents))
                .font(.body.weight(.semibold))
            Menu {
                Button {
                    editingPlan = plan
                } label: {
                    Label("编辑", systemImage: "pencil")
                }
                if plan.paused {
                    Button {
                        resume(plan)
                    } label: {
                        Label("恢复", systemImage: "play")
                    }
                } else if !plan.isFinished {
                    Button {
                        plan.paused = true
                        try? context.save()
                    } label: {
                        Label("暂停", systemImage: "pause")
                    }
                }
                Button(role: .destructive) {
                    context.delete(plan)
                    try? context.save()
                } label: {
                    Label("删除计划", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(Theme.muted(scheme))
            }
        }
        .padding(.vertical, 4)
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    private func planSubtitle(_ plan: RecurringPlan) -> String {
        var parts = ["\(plan.categoryName) · \(plan.cycleLabel)"]
        if let next = Store.nextDate(plan: plan) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "M月d日"
            parts.append("下次 \(f.string(from: next))")
        }
        if plan.endType == 2 && plan.totalCount > 0 {
            parts.append("已记 \(plan.generatedCount)/\(plan.totalCount) 次")
        }
        return parts.joined(separator: " · ")
    }

    private func resume(_ plan: RecurringPlan) {
        let cal = Calendar.current
        // 跳过暂停期：从今天开始记
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date()))
        if let yesterday {
            if let last = plan.lastGeneratedDate {
                plan.lastGeneratedDate = max(last, yesterday)
            } else {
                plan.lastGeneratedDate = yesterday
            }
        }
        plan.paused = false
        try? context.save()
        Store.generateRecurring(context: context)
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
