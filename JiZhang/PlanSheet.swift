import SwiftUI
import SwiftData

struct PlanSheet: View {
    var editing: RecurringPlan? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var categoryName: String = "基金定投"
    @State private var cycle: String = "daily"
    @State private var weekday: Int = 2
    @State private var dayOfMonth: Int = 1
    @State private var startDate: Date = Date()
    @State private var endType: Int = 0
    @State private var endDate: Date = Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date()
    @State private var totalCountText: String = ""

    private let cycles: [(String, String)] = [
        ("daily", "每天"), ("weekdays", "工作日"), ("weekly", "每周"),
        ("biweekly", "每两周"), ("monthly", "每月")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    fieldCard(title: "计划名称") {
                        TextField("如：沪深300定投", text: $name)
                    }
                    fieldCard(title: "每笔金额") {
                        HStack {
                            Text("¥").font(.headline)
                            TextField("0.00", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(.headline)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("分类").font(.caption).foregroundStyle(Theme.muted(scheme))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 10) {
                            ForEach(categories.filter { !$0.isIncome }) { cat in
                                Button {
                                    categoryName = cat.name
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle().fill(Color(hex: cat.colorHex)).frame(width: 8, height: 8)
                                        Text(cat.name).font(.subheadline)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity)
                                    .background(categoryName == cat.name ? Theme.accent : Theme.card(scheme))
                                    .foregroundStyle(categoryName == cat.name ? Color.white : Color.primary)
                                    .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("周期").font(.caption).foregroundStyle(Theme.muted(scheme))
                        HStack(spacing: 8) {
                            ForEach(cycles, id: \.0) { item in
                                Button {
                                    cycle = item.0
                                } label: {
                                    Text(item.1)
                                        .font(.subheadline.weight(.medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                        .background(cycle == item.0 ? Theme.accent : Theme.card(scheme))
                                        .foregroundStyle(cycle == item.0 ? Color.white : Color.primary)
                                        .clipShape(Capsule())
                                }
                            }
                            Spacer()
                        }
                        if cycle == "weekly" || cycle == "biweekly" {
                            HStack(spacing: 8) {
                                ForEach(1...7, id: \.self) { wd in
                                    Button {
                                        weekday = wd
                                    } label: {
                                        Text(String(RecurringPlan.weekdayName(wd).suffix(1)))
                                            .font(.subheadline)
                                            .frame(width: 38, height: 38)
                                            .background(weekday == wd ? Theme.accent : Theme.card(scheme))
                                            .foregroundStyle(weekday == wd ? Color.white : Color.primary)
                                            .clipShape(Circle())
                                    }
                                }
                                Spacer()
                            }
                        }
                        if cycle == "monthly" {
                            Stepper("每月 \(dayOfMonth) 号", value: $dayOfMonth, in: 1...31)
                                .padding(12)
                                .cardStyle()
                        }
                    }

                    HStack {
                        Text("开始日期").font(.subheadline).foregroundStyle(Theme.muted(scheme))
                        Spacer()
                        DatePicker("", selection: $startDate, displayedComponents: .date)
                            .labelsHidden()
                    }
                    .padding(14)
                    .cardStyle()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("结束条件").font(.caption).foregroundStyle(Theme.muted(scheme))
                        HStack(spacing: 8) {
                            endChip(title: "长期", value: 0)
                            endChip(title: "到某日", value: 1)
                            endChip(title: "共N次", value: 2)
                            Spacer()
                        }
                        if endType == 1 {
                            HStack {
                                Text("结束日期").font(.subheadline).foregroundStyle(Theme.muted(scheme))
                                Spacer()
                                DatePicker("", selection: $endDate, displayedComponents: .date)
                                    .labelsHidden()
                            }
                            .padding(14)
                            .cardStyle()
                        }
                        if endType == 2 {
                            fieldCard(title: "总次数") {
                                TextField("如：365", text: $totalCountText)
                                    .keyboardType(.numberPad)
                            }
                        }
                    }

                    Text("到期自动入账（当天 09:00），记为普通支出，明细带「重复」标记。")
                        .font(.caption)
                        .foregroundStyle(Theme.muted(scheme))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        save()
                    } label: {
                        Text(editing == nil ? "创建计划" : "保存修改")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Theme.accent)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .disabled(Money.parseCents(amountText) == nil)
                    .opacity(Money.parseCents(amountText) == nil ? 0.5 : 1)
                }
                .padding(20)
            }
            .background(Theme.background(scheme))
            .navigationTitle(editing == nil ? "新建重复计划" : "编辑计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear {
                if let editing {
                    name = editing.name
                    amountText = Money.text(cents: editing.amountCents)
                    categoryName = editing.categoryName
                    cycle = editing.cycle
                    weekday = editing.weekday
                    dayOfMonth = editing.dayOfMonth
                    startDate = editing.startDate
                    endType = editing.endType
                    if let end = editing.endDate { endDate = end }
                    if editing.totalCount > 0 { totalCountText = String(editing.totalCount) }
                }
            }
        }
    }

    private func endChip(title: String, value: Int) -> some View {
        Button {
            endType = value
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(endType == value ? Theme.accent : Theme.card(scheme))
                .foregroundStyle(endType == value ? Color.white : Color.primary)
                .clipShape(Capsule())
        }
    }

    @ViewBuilder
    private func fieldCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(Theme.muted(scheme))
            content()
                .padding(14)
                .cardStyle()
        }
    }

    private func save() {
        guard let cents = Money.parseCents(amountText) else { return }
        let planName = name.trimmingCharacters(in: .whitespaces).isEmpty ? categoryName : name
        let total = Int(totalCountText) ?? 0
        if let editing {
            editing.name = planName
            editing.amountCents = cents
            editing.categoryName = categoryName
            editing.cycle = cycle
            editing.weekday = weekday
            editing.dayOfMonth = dayOfMonth
            editing.startDate = startDate
            editing.endType = endType
            editing.endDate = endType == 1 ? endDate : nil
            editing.totalCount = endType == 2 ? total : 0
        } else {
            context.insert(RecurringPlan(
                name: planName,
                amountCents: cents,
                categoryName: categoryName,
                cycle: cycle,
                weekday: weekday,
                dayOfMonth: dayOfMonth,
                startDate: startDate,
                endType: endType,
                endDate: endType == 1 ? endDate : nil,
                totalCount: endType == 2 ? total : 0
            ))
        }
        try? context.save()
        Store.generateRecurring(context: context)
        dismiss()
    }
}
