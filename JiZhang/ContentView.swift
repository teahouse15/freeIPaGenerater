import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedTab: Int = 0
    @State private var showEntry: Bool = false
    @State private var clipboardBox: ClipboardImageBox? = nil
    @State private var showClipboardPrompt: Bool = false
    @State private var pendingClipboardImage: UIImage? = nil

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case 0: HomeView()
                case 1: DetailView()
                default: BillsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 右下角悬浮 + 按钮
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button {
                        showEntry = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 60, height: 60)
                            .background(Theme.accent)
                            .clipShape(Circle())
                            .shadow(color: Theme.accent.opacity(0.4), radius: 12, x: 0, y: 6)
                    }
                    .padding(.trailing, 22)
                    .padding(.bottom, 96)
                }
            }

            // 悬浮胶囊底栏
            HStack(spacing: 4) {
                tabButton(index: 0, title: "本周期", icon: "house")
                tabButton(index: 1, title: "明细", icon: "list.bullet")
                tabButton(index: 2, title: "账单", icon: "chart.bar")
            }
            .padding(6)
            .background(Theme.card(scheme).opacity(0.95))
            .clipShape(Capsule())
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.4 : 0.08), radius: 16, x: 0, y: 6)
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .background(Theme.background(scheme))
        .sheet(isPresented: $showEntry) {
            EntrySheet()
        }
        .sheet(item: $clipboardBox) { box in
            EntrySheet(prefillImage: box.image)
        }
        .alert("检测到剪贴板截图", isPresented: $showClipboardPrompt) {
            Button("识别记账") {
                if let pendingClipboardImage {
                    clipboardBox = ClipboardImageBox(image: pendingClipboardImage)
                }
                pendingClipboardImage = nil
            }
            Button("不用了", role: .cancel) {
                pendingClipboardImage = nil
            }
        } message: {
            Text("剪贴板里有一张新截图，要识别金额记一笔吗？")
        }
        .onAppear {
            Store.seedIfNeeded(context: context)
            Store.generateRecurring(context: context)
            checkClipboard()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Store.generateRecurring(context: context)
                checkClipboard()
            }
        }
    }

    private func tabButton(index: Int, title: String, icon: String) -> some View {
        Button {
            selectedTab = index
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                Text(title)
                    .font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(selectedTab == index ? Theme.highlight(scheme) : Color.clear)
            .foregroundStyle(selectedTab == index ? Theme.accent : Theme.muted(scheme))
            .clipShape(Capsule())
        }
    }

    /// 剪贴板有新图片时提示识别。用 changeCount 判断新旧，避免每次进 App 都读图触发粘贴提示。
    private func checkClipboard() {
        let pasteboard = UIPasteboard.general
        guard pasteboard.hasImages else { return }
        let changeCount = pasteboard.changeCount
        let handled = UserDefaults.standard.integer(forKey: "clipboardHandledChangeCount")
        guard changeCount != handled else { return }
        UserDefaults.standard.set(changeCount, forKey: "clipboardHandledChangeCount")
        // 真正读图会触发系统粘贴提示，这是预期行为
        guard let image = pasteboard.image else { return }
        pendingClipboardImage = image
        showClipboardPrompt = true
    }
}

struct ClipboardImageBox: Identifiable {
    let id = UUID()
    let image: UIImage
}
