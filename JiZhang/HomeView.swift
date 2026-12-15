import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.colorScheme) private var scheme
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query private var categories: [Category]
    @Query private var settingsList: [AppSettings]

    @State private var editingTxn: Transaction? = nil
    @State private var anomalyRefresh: Int = 0

    private var monthTxns: [Transaction] {
        let (start, end) = DateFmt.monthRange(Date())
        return transactions.filter { $0.date >= start && $0.date < end }
    }
    private var monthExpense: Int { monthTxns.filter { !$0.isIncome }.reduce(0) { $0 + $1.amountCents } }
    private var monthIncome: Int { monthTxns.filter { $0.isIncome }.reduce(0) { $0 + $1.amountCents } }
    private var threshold: Int { settingsList.first?.anomalyThresholdCents ?? 100_000 }
    private var anomalies: [Store.Anomaly] {
        _ = anomalyRefresh
        return Store.anomalies(transactions: transactions, thresholdCents: threshold)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 本周期已花大卡
                VStack(alignment: .leading, spacing: 8) {
                    Text("本周期已花")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted(scheme))
                    Text(Money.format(cents: monthExpense))
                        .font(.system(size: 44, weight: .bold))
                    Text("\(DateFmt.monthLabel(Date())) · 共 \(monthTxns.filter { !$0.isIncome }.count) 笔支出")
                        .font(.caption)
                        .foregroundStyle(Theme.muted(scheme))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
                .cardStyle()

                // 异常提醒
                ForEach(anomalies) { anomaly in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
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
                    .background(Color.orange.opacity(scheme == .dark ? 0.18 : 0.12))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                }

                // 收入 / 结余两卡
                HStack(spacing: 16) {
                    summaryCard(title: "本月收入", cents: monthIncome, color: .green)
                    summaryCard(title: "本月结余", cents: monthIncome - monthExpense, color: Theme.accent)
                }

                // 最近记的
                VStack(alignment: .leading, spacing: 4) {
                    Text("最近记的")
                        .font(.headline)
                        .padding(.bottom, 6)
                    if transactions.isEmpty {
                        Text("这个周期还没记过账。点右下角的 + 记一笔，或截一张付款图识别入账。")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted(scheme))
                    } else {
                        ForEach(Array(transactions.prefix(8))) { txn in
                            Button {
                                editingTxn = txn
                            } label: {
                                TransactionRow(txn: txn, colorHex: colorHex(for: txn))
                            }
                            .buttonStyle(.plain)
                            if txn.id != transactions.prefix(8).last?.id {
                                Divider().opacity(0.5)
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
        .sheet(item: $editingTxn) { txn in
            EntrySheet(editing: txn)
        }
    }

    private func summaryCard(title: String, cents: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted(scheme))
            Text(Money.format(cents: cents))
                .font(.title3.weight(.bold))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .cardStyle()
    }

    private func colorHex(for txn: Transaction) -> String {
        categories.first(where: { $0.name == txn.categoryName && $0.isIncome == txn.isIncome })?.colorHex ?? "#9AA0A6"
    }
}
