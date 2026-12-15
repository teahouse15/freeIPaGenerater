import SwiftUI
import SwiftData

@main
struct JiZhangApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Transaction.self, Category.self, RecurringPlan.self, AppSettings.self])
    }
}
