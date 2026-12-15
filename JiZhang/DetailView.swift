import SwiftUI
import SwiftData

struct DetailView: View {
    @Environment(\.colorScheme) private var scheme
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var searchText: String = ""
    @State private var filterCategory: String? = nil // nil = 全部分类
    @State private var editingTxn: Transaction? = nil

    private var filtered: [Transaction] {
        let (start, end) = DateFmt.monthRange(Date())
        return transactions.filter { txn in
            guard txn.date >= start && txn.date < end else { return false }
            if let filterCategory, txn.categoryName != filterCategory { return false }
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

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 搜索 + 分类筛选
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(Theme.muted(scheme))
                        TextField("搜索备注/分类/金额", text: $searchText)
                            .font(.subheadline)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .cardStyle()

                    Menu {
                        Button {
                            filterCategory = nil
                        } label: {
                            if filterCategory == nil {
                                Label("全部分类", systemImage: "checkmark")
                            } else {
                                Text("全部分类")
                            }
                        }
                        ForEach(allCategoryNames, id: \.self) { name in
                            Button {
                                filterCategory = name
                            } label: {
                                if filterCategory == name {
                                    Label(name, systemImage: "checkmark")
                                } else {
                                    Text(name)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if let filterCategory {
                                Circle()
                                    .fill(Color(hex: colorHex(name: filterCategory)))
                                    .frame(width: 8, height: 8)
                                Text(filterCategory)
                            } else {
                                Text("全部分类")
                            }
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.bold))
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(filterCategory == nil ? Theme.card(scheme) : Theme.highlight(scheme))
                        .foregroundStyle(filterCategory == nil ? Color.primary : Theme.accent)
                        .clipShape(Capsule())
                    }
                }

                if groupedByDay.isEmpty {
                    EmptyHint(text: "本月没有符合条件的记录。")
                } else {
                    ForEach(groupedByDay, id: \.day) { group in
                        dayCard(day: group.day, items: group.items)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(Theme.background(scheme))
        .sheet(item: $editingTxn) { txn in
            EntrySheet(editing: txn)
        }
    }

    private var allCategoryNames: [String] {
        var seen: [String] = []
        for cat in categories where !seen.contains(cat.name) {
            seen.append(cat.name)
        }
        return seen
    }

    private func dayCard(day: Date, items: [Transaction]) -> some View {
        let expense = items.filter { !$0.isIncome }.reduce(0) { $0 + $1.amountCents }
        let income = items.filter { $0.isIncome }.reduce(0) { $0 + $1.amountCents }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(DateFmt.dayTitle(day))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(daySummary(expense: expense, income: income))
                    .font(.caption)
                    .foregroundStyle(Theme.muted(scheme))
            }
            .padding(.bottom, 6)
            ForEach(items) { txn in
                Button {
                    editingTxn = txn
                } label: {
                    TransactionRow(txn: txn, colorHex: colorHex(for: txn))
                }
                .buttonStyle(.plain)
                if txn.id != items.last?.id {
                    Divider().opacity(0.5)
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

    private func colorHex(name: String) -> String {
        categories.first(where: { $0.name == name })?.colorHex ?? "#9AA0A6"
    }

    private func colorHex(for txn: Transaction) -> String {
        categories.first(where: { $0.name == txn.categoryName && $0.isIncome == txn.isIncome })?.colorHex ?? "#9AA0A6"
    }
}
