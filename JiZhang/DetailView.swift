import SwiftUI
import SwiftData

/// Tab 2 流水：搜索 + 筛选胶囊 + 固定周期计划 + 按天分组账本
struct DetailView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.modelContext) private var context
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \RecurringPlan.createdAt) private var plans: [RecurringPlan]

    @State private var selectedMonth: Date = Date()
    @State private var searchText: String = ""
    /// all / expense / income / recurring / cat:<分类名>
    @State private var filter: String = "all"
    @State private var editingTxn: Transaction? = nil
    @State private var showNewPlan: Bool = false
    @State private var editingPlan: RecurringPlan? = nil
    @State private var plansExpanded: Bool = false

    private var filtered: [Transaction] {
        let (start, end) = DateFmt.monthRange(selectedMonth)
        return transactions.filter { txn in
            guard txn.date >= start && txn.date < end else { return false }
            switch filter {
            case "expense": if txn.isIncome { return false }
            case "income": if !txn.isIncome { return false }
            case "recurring": if !txn.isRecurring { return false }
            default:
                if filter.hasPrefix("cat:") {
                    let name = String(filter.dropFirst(4))
                    if txn.categoryName != name { return false }
                }
            }
            if !searchText.isEmpty {
                let q = searchText.lowercased()
                let hit = txn.note.lowercased().contains(q)
                    || txn.categoryName.lowercased().contains(q)
                    || Money.text(cents: txn.amountCents).contains(q)
                if !hit { return false }
            }
            return true
        }
    }

    private var groupedByDay: [(day: Date, items: [Transaction])] {
        let cal = Calendar.current
        var dict: [Date: [Transaction]] = [:]
        for txn in filtered {
            dict[cal.startOfDay(for: txn.date), default: []].append(txn)
        }
        return dict.keys.sorted(by: >).map { (day: $0, items: dict[$0] ?? []) }
    }

    private var enabledPlans: [RecurringPlan] {
        plans.filter { !$0.paused && !$0.isFinished }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                PageHeader(title: "流水", selectedMonth: $selectedMonth) {
                    Button {
                        showNewPlan = true
                    } label: {
                        Text("+ 计划")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Theme.highlight(scheme))
                            .foregroundStyle(Theme.accent)
                            .clipShape(Capsule())
                    }
                }

                // 搜索框
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Theme.muted(scheme))
                    TextField("搜索商户、备注或金额", text: $searchText)
                        .font(.subheadline)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background(Theme.card(scheme))
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.30 : 0.04), radius: 12, x: 0, y: 3)

                filterChips

                plansCard

                if groupedByDay.isEmpty {
                    EmptyHint(text: "这个月没有符合条件的记录。")
                } else {
                    ForEach(groupedByDay, id: \.day) { group in
                        dayCard(day: group.day, items: group.items)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 110)
        }
        .background(Theme.background(scheme))
        .sheet(item: $editingTxn) { txn in
            EntrySheet(editing: txn)
        }
        .sheet(isPresented: $showNewPlan) {
            PlanSheet()
        }
        .sheet(item: $editingPlan) { plan in
            PlanSheet(editing: plan)
        }
    }

    // MARK: - 筛选胶囊条

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "全部", value: "all")
                chip(title: "仅支出", value: "expense")
                chip(title: "仅收入", value: "income")
                chip(title: "重复记账", value: "recurring")
                ForEach(allCategoryNames, id: \.self) { name in
                    chip(title: name, value: "cat:\(name)")
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
    }

    private func chip(title: String, value: String) -> some View {
        let selected = filter == value
        return Button {
            filter = value
        } label: {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(selected ? Theme.accent : Theme.card(scheme))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.30 : 0.04), radius: 8, x: 0, y: 2)
        }
    }

    private var allCategoryNames: [String] {
        var seen: [String] = []
        for cat in categories where !seen.contains(cat.name) {
            seen.append(cat.name)
        }
        return seen
    }

    // MARK: - 固定周期计划卡

    private var plansCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("固定周期计划")
                    .font(.headline)
                Spacer()
                Button {
                    plansExpanded.toggle()
                } label: {
                    Text("\(enabledPlans.count) 项启用 \(plansExpanded ? "⌄" : "›")")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
            }
            if plans.isEmpty {
                Text("还没有重复计划。基金定投、房租这类固定支出，点右上角「+ 计划」建一个，到期自动入账。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted(scheme))
            } else if plansExpanded {
                ForEach(plans) { plan in
                    planRow(plan)
                    if plan.id != plans.last?.id {
                        Divider().overlay(Theme.divider(scheme))
                    }
                }
            } else if enabledPlans.isEmpty {
                Text("计划都已暂停或结束，点右上角展开管理。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted(scheme))
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(enabledPlans) { plan in
                        Button {
                            editingPlan = plan
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(plan.name)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(Money.format(cents: plan.amountCents))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                }
                                Text("\(plan.cycleLabel)自动入账")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted(scheme))
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.background(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .cardStyle()
    }

    private func planRow(_ plan: RecurringPlan) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(plan.name).font(.body.weight(.medium))
                    if plan.paused {
                        badge("已暂停", color: Theme.warning)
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
                .monospacedDigit()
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

    // MARK: - 按天流水卡

    private func dayCard(day: Date, items: [Transaction]) -> some View {
        let expense = items.filter { !$0.isIncome }.reduce(0) { $0 + $1.amountCents }
        let income = items.filter { $0.isIncome }.reduce(0) { $0 + $1.amountCents }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(DateFmt.dayTitle(day))
                    .font(.headline)
                Spacer()
                Text(daySummary(expense: expense, income: income))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted(scheme))
            }
            .padding(.bottom, 6)
            ForEach(items) { txn in
                Button {
                    editingTxn = txn
                } label: {
                    TransactionRow(txn: txn, colorHex: colorHex(for: txn), expenseRed: true)
                }
                .buttonStyle(.plain)
                if txn.id != items.last?.id {
                    Divider().overlay(Theme.divider(scheme))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .cardStyle()
    }

    private func daySummary(expense: Int, income: Int) -> String {
        var parts: [String] = []
        if expense > 0 { parts.append("支 \(Money.format(cents: expense))") }
        if income > 0 { parts.append("收 \(Money.format(cents: income))") }
        return parts.joined(separator: " · ")
    }

    private func colorHex(for txn: Transaction) -> String {
        categories.first(where: { $0.name == txn.categoryName && $0.isIncome == txn.isIncome })?.colorHex ?? "#9AA0A6"
    }
}
