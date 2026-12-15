import Foundation
import SwiftData

@Model
final class Transaction {
    var amountCents: Int
    var isIncome: Bool
    var categoryName: String
    var date: Date
    var note: String
    var isRecurring: Bool
    var createdAt: Date

    init(amountCents: Int, isIncome: Bool, categoryName: String, date: Date, note: String = "", isRecurring: Bool = false) {
        self.amountCents = amountCents
        self.isIncome = isIncome
        self.categoryName = categoryName
        self.date = date
        self.note = note
        self.isRecurring = isRecurring
        self.createdAt = Date()
    }
}

@Model
final class Category {
    var name: String
    var isIncome: Bool
    var colorHex: String
    var sortOrder: Int

    init(name: String, isIncome: Bool, colorHex: String, sortOrder: Int) {
        self.name = name
        self.isIncome = isIncome
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

@Model
final class RecurringPlan {
    var name: String
    var amountCents: Int
    var categoryName: String
    /// daily / weekdays / weekly / biweekly / monthly
    var cycle: String
    /// 1 = Sunday ... 7 = Saturday (Calendar weekday), for weekly/biweekly
    var weekday: Int
    /// 1...31 for monthly
    var dayOfMonth: Int
    var startDate: Date
    /// 0 = forever, 1 = until endDate, 2 = total count
    var endType: Int
    var endDate: Date?
    var totalCount: Int
    var generatedCount: Int
    var paused: Bool
    var lastGeneratedDate: Date?
    var createdAt: Date

    init(name: String, amountCents: Int, categoryName: String, cycle: String,
         weekday: Int = 2, dayOfMonth: Int = 1, startDate: Date = Date(),
         endType: Int = 0, endDate: Date? = nil, totalCount: Int = 0) {
        self.name = name
        self.amountCents = amountCents
        self.categoryName = categoryName
        self.cycle = cycle
        self.weekday = weekday
        self.dayOfMonth = dayOfMonth
        self.startDate = startDate
        self.endType = endType
        self.endDate = endDate
        self.totalCount = totalCount
        self.generatedCount = 0
        self.paused = false
        self.lastGeneratedDate = nil
        self.createdAt = Date()
    }

    var cycleLabel: String {
        switch cycle {
        case "daily": return "每天"
        case "weekdays": return "工作日"
        case "weekly": return "每\(Self.weekdayName(weekday))"
        case "biweekly": return "每两周\(Self.weekdayName(weekday))"
        case "monthly": return "每月\(dayOfMonth)号"
        default: return cycle
        }
    }

    static func weekdayName(_ weekday: Int) -> String {
        let names = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        guard weekday >= 1 && weekday <= 7 else { return "周一" }
        return names[weekday]
    }

    var isFinished: Bool {
        if endType == 2 && totalCount > 0 && generatedCount >= totalCount { return true }
        if endType == 1, let end = endDate, Calendar.current.startOfDay(for: Date()) > Calendar.current.startOfDay(for: end) { return true }
        return false
    }
}

@Model
final class AppSettings {
    /// 单笔异常阈值（分），默认 ¥1000
    var anomalyThresholdCents: Int

    init(anomalyThresholdCents: Int = 100_000) {
        self.anomalyThresholdCents = anomalyThresholdCents
    }
}
