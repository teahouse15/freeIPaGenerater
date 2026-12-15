import SwiftUI
import SwiftData

struct TransactionRow: View {
    let txn: Transaction
    let colorHex: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(hex: colorHex))
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(txn.categoryName)
                        .font(.body)
                    if txn.isRecurring {
                        Text("重复")
                            .font(.caption2)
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
                .foregroundStyle(txn.isIncome ? Color.green : Color.primary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        let time = DateFmt.time(txn.date)
        if txn.note.isEmpty { return time }
        return "\(txn.note) · \(time)"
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
