import Foundation
import SwiftData

enum Store {
    static let defaultExpenseCategories: [(String, String)] = [
        ("餐饮", "#F59E6C"), ("交通", "#5B9BD5"), ("购物", "#E87FA1"),
        ("居住", "#7FB069"), ("娱乐", "#B388EB"), ("医疗", "#E4572E"),
        ("教育", "#4ECDC4"), ("基金定投", "#8B7CF0"), ("其他", "#9AA0A6")
    ]
    static let defaultIncomeCategories: [(String, String)] = [
        ("工资", "#7FB069"), ("奖金", "#F2C14E"), ("理财", "#5B9BD5"), ("其他", "#9AA0A6")
    ]

    @MainActor
    static func seedIfNeeded(context: ModelContext) {
        let catCount = (try? context.fetchCount(FetchDescriptor<Category>())) ?? 0
        if catCount == 0 {
            var order = 0
            for (name, hex) in defaultExpenseCategories {
                context.insert(Category(name: name, isIncome: false, colorHex: hex, sortOrder: order))
                order += 1
            }
            order = 0
            for (name, hex) in defaultIncomeCategories {
                context.insert(Category(name: name, isIncome: true, colorHex: hex, sortOrder: order))
                order += 1
            }
        }
        let setCount = (try? context.fetchCount(FetchDescriptor<AppSettings>())) ?? 0
        if setCount == 0 {
            context.insert(AppSettings())
        }
        try? context.save()
    }

    // MARK: - 重复计划自动入账

    @MainActor
    static func generateRecurring(context: ModelContext) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let plans = (try? context.fetch(FetchDescriptor<RecurringPlan>())) ?? []
        var changed = false

        for plan in plans where !plan.paused {
            // 起点：lastGeneratedDate 的次日，或 startDate
            var cursor: Date
            if let last = plan.lastGeneratedDate {
                cursor = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: last)) ?? today
            } else {
                cursor = cal.startOfDay(for: plan.startDate)
            }
            if cursor < cal.startOfDay(for: plan.startDate) {
                cursor = cal.startOfDay(for: plan.startDate)
            }

            var iterations = 0
            while cursor <= today && iterations < 400 {
                iterations += 1
                if plan.endType == 1, let end = plan.endDate, cursor > cal.startOfDay(for: end) { break }
                if plan.endType == 2 && plan.totalCount > 0 && plan.generatedCount >= plan.totalCount { break }

                if isOccurrence(plan: plan, day: cursor, cal: cal) {
                    let fireDate = cal.date(bySettingHour: 9, minute: 0, second: 0, of: cursor) ?? cursor
                    let txn = Transaction(
                        amountCents: plan.amountCents,
                        isIncome: false,
                        categoryName: plan.categoryName,
                        date: fireDate,
                        note: plan.name,
                        isRecurring: true
                    )
                    context.insert(txn)
                    plan.generatedCount += 1
                    changed = true
                }
                plan.lastGeneratedDate = cursor
                guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
        }
        if changed { try? context.save() }
    }

    static func isOccurrence(plan: RecurringPlan, day: Date, cal: Calendar) -> Bool {
        let weekday = cal.component(.weekday, from: day) // 1=Sun
        switch plan.cycle {
        case "daily":
            return true
        case "weekdays":
            return weekday >= 2 && weekday <= 6
        case "weekly":
            return weekday == plan.weekday
        case "biweekly":
            guard weekday == plan.weekday else { return false }
            let anchor = cal.startOfDay(for: plan.startDate)
            let days = cal.dateComponents([.day], from: anchor, to: cal.startOfDay(for: day)).day ?? 0
            let weeks = days / 7
            return weeks % 2 == 0
        case "monthly":
            let lastDay = cal.range(of: .day, in: .month, for: day)?.count ?? 28
            let target = min(plan.dayOfMonth, lastDay)
            return cal.component(.day, from: day) == target
        default:
            return false
        }
    }

    /// 下次入账日期（展示用）
    static func nextDate(plan: RecurringPlan) -> Date? {
        if plan.paused || plan.isFinished { return nil }
        let cal = Calendar.current
        var cursor = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        if cursor < cal.startOfDay(for: plan.startDate) {
            cursor = cal.startOfDay(for: plan.startDate)
        }
        for _ in 0..<400 {
            if plan.endType == 1, let end = plan.endDate, cursor > cal.startOfDay(for: end) { return nil }
            if isOccurrence(plan: plan, day: cursor, cal: cal) { return cursor }
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { return nil }
            cursor = next
        }
        return nil
    }

    // MARK: - 异常提醒

    struct Anomaly: Identifiable {
        let id: String
        let message: String
    }

    static func anomalies(transactions: [Transaction], thresholdCents: Int) -> [Anomaly] {
        let cal = Calendar.current
        let now = Date()
        let (mStart, mEnd) = DateFmt.monthRange(now)
        let lastMonthDate = cal.date(byAdding: .month, value: -1, to: now) ?? now
        let (lStart, lEnd) = DateFmt.monthRange(lastMonthDate)
        let monthKey = "\(cal.component(.year, from: now))-\(cal.component(.month, from: now))"

        var result: [Anomaly] = []

        // 单笔超阈值
        let bigOnes = transactions.filter {
            !$0.isIncome && $0.date >= mStart && $0.date < mEnd && $0.amountCents > thresholdCents
        }
        if let biggest = bigOnes.max(by: { $0.amountCents < $1.amountCents }) {
            let id = "large-\(monthKey)"
            if !UserDefaults.standard.bool(forKey: "dismiss-\(id)") {
                result.append(Anomaly(
                    id: id,
                    message: "本月有单笔大额支出：\(biggest.categoryName) \(Money.format(cents: biggest.amountCents))，超过阈值 \(Money.format(cents: thresholdCents))"
                ))
            }
        }

        // 分类本月超上月整月
        var thisMonth: [String: Int] = [:]
        var lastMonth: [String: Int] = [:]
        for t in transactions where !t.isIncome {
            if t.date >= mStart && t.date < mEnd {
                thisMonth[t.categoryName, default: 0] += t.amountCents
            } else if t.date >= lStart && t.date < lEnd {
                lastMonth[t.categoryName, default: 0] += t.amountCents
            }
        }
        for (cat, amount) in thisMonth.sorted(by: { $0.value > $1.value }) {
            if let last = lastMonth[cat], last > 0, amount > last {
                let id = "cat-\(cat)-\(monthKey)"
                if !UserDefaults.standard.bool(forKey: "dismiss-\(id)") {
                    result.append(Anomaly(
                        id: id,
                        message: "\(cat)本月已花 \(Money.format(cents: amount))，超过上月整月 \(Money.format(cents: last))"
                    ))
                }
            }
        }
        return result
    }

    static func dismissAnomaly(id: String) {
        UserDefaults.standard.set(true, forKey: "dismiss-\(id)")
    }
}
