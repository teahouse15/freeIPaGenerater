import SwiftUI
import SwiftData
import PhotosUI

struct EntrySheet: View {
    /// nil = 新建；非 nil = 编辑
    var editing: Transaction? = nil
    /// 剪贴板自动检测传入的预填图片
    var prefillImage: UIImage? = nil
    /// 快捷分类胶囊传入的预选分类
    var defaultCategory: String? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var amountText: String = ""
    @State private var isIncome: Bool = false
    @State private var categoryName: String = "餐饮"
    @State private var date: Date = Date()
    @State private var note: String = ""
    @State private var photoItem: PhotosPickerItem? = nil
    @State private var recognizing: Bool = false
    @State private var recognizeStart: Date? = nil
    @State private var highlightAmount: Bool = false
    @State private var highlightCategory: Bool = false
    @State private var alertMessage: String? = nil
    @State private var showDeleteConfirm: Bool = false
    @State private var showAddCategory: Bool = false
    @State private var newCategoryName: String = ""

    private var visibleCategories: [Category] {
        categories.filter { $0.isIncome == isIncome }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if editing == nil {
                        HStack(spacing: 12) {
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                Label("截图识别", systemImage: "photo.on.rectangle")
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(Theme.highlight(scheme))
                                    .foregroundStyle(Theme.accent)
                                    .clipShape(Capsule())
                            }
                            Button {
                                recognizeClipboard()
                            } label: {
                                Label("识别剪贴板截图", systemImage: "doc.on.clipboard")
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(Theme.highlight(scheme))
                                    .foregroundStyle(Theme.accent)
                                    .clipShape(Capsule())
                            }
                            Spacer()
                        }
                        if recognizing {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(recognizeElapsedText)
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted(scheme))
                                Spacer()
                            }
                        }
                    }

                    // 收支切换
                    HStack(spacing: 0) {
                        toggleButton(title: "支出", selected: !isIncome) {
                            isIncome = false
                            if !visibleCategories.contains(where: { $0.name == categoryName }) {
                                categoryName = visibleCategories.first?.name ?? "其他"
                            }
                        }
                        toggleButton(title: "收入", selected: isIncome) {
                            isIncome = true
                            if !visibleCategories.contains(where: { $0.name == categoryName }) {
                                categoryName = visibleCategories.first?.name ?? "其他"
                            }
                        }
                    }
                    .padding(4)
                    .background(Theme.highlight(scheme))
                    .clipShape(Capsule())

                    // 金额
                    VStack(alignment: .leading, spacing: 6) {
                        Text("金额")
                            .font(.caption)
                            .foregroundStyle(Theme.muted(scheme))
                        HStack {
                            Text("¥")
                                .font(.title2.weight(.bold))
                            TextField("0.00", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(.title2.weight(.bold))
                        }
                        .padding(14)
                        .background(highlightAmount ? Theme.highlight(scheme) : Theme.card(scheme))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        if highlightAmount {
                            Text("金额是识别猜的，请核对")
                                .font(.caption2)
                                .foregroundStyle(Theme.accent)
                        }
                    }

                    // 分类 chips
                    VStack(alignment: .leading, spacing: 8) {
                        Text("分类")
                            .font(.caption)
                            .foregroundStyle(Theme.muted(scheme))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 10) {
                            ForEach(visibleCategories) { cat in
                                Button {
                                    categoryName = cat.name
                                    highlightCategory = false
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle().fill(Color(hex: cat.colorHex)).frame(width: 8, height: 8)
                                        Text(cat.name).font(.subheadline)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity)
                                    .background(chipBackground(cat))
                                    .foregroundStyle(categoryName == cat.name ? Color.white : Color.primary)
                                    .clipShape(Capsule())
                                }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        context.delete(cat)
                                        try? context.save()
                                    } label: {
                                        Label("删除分类", systemImage: "trash")
                                    }
                                }
                            }
                            Button {
                                showAddCategory = true
                            } label: {
                                Label("新增", systemImage: "plus")
                                    .font(.subheadline)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity)
                                    .background(Theme.card(scheme))
                                    .foregroundStyle(Theme.accent)
                                    .clipShape(Capsule())
                            }
                        }
                        if highlightCategory {
                            Text("分类没猜准，请确认")
                                .font(.caption2)
                                .foregroundStyle(Theme.accent)
                        }
                    }

                    // 日期时间
                    HStack {
                        Text("时间")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted(scheme))
                        Spacer()
                        DatePicker("", selection: $date, displayedComponents: [.date, .hourAndMinute])
                            .labelsHidden()
                    }
                    .padding(14)
                    .cardStyle()

                    // 备注
                    TextField("备注（商家/说明）", text: $note)
                        .padding(14)
                        .cardStyle()

                    Button {
                        save()
                    } label: {
                        Text(editing == nil ? "保存" : "保存修改")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Theme.accent)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .disabled(Money.parseCents(amountText) == nil)
                    .opacity(Money.parseCents(amountText) == nil ? 0.5 : 1)

                    if editing != nil {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Text("删除这笔")
                                .font(.subheadline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .cardStyle()
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.background(scheme))
            .navigationTitle(editing == nil ? "记一笔" : "编辑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .alert("提示", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("好", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
            .confirmationDialog("删除这笔记录？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    if let editing {
                        context.delete(editing)
                        try? context.save()
                    }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
            .alert("新增分类", isPresented: $showAddCategory) {
                TextField("分类名", text: $newCategoryName)
                Button("添加") { addCategory() }
                Button("取消", role: .cancel) { newCategoryName = "" }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        await recognize(image: image)
                    }
                    photoItem = nil
                }
            }
            .onAppear {
                if let editing {
                    amountText = Money.text(cents: editing.amountCents)
                    isIncome = editing.isIncome
                    categoryName = editing.categoryName
                    date = editing.date
                    note = editing.note
                } else if let prefillImage {
                    Task { await recognize(image: prefillImage) }
                } else if let defaultCategory {
                    categoryName = defaultCategory
                }
            }
        }
    }

    private var recognizeElapsedText: String {
        guard let start = recognizeStart else { return "识别中…" }
        let secs = Int(Date().timeIntervalSince(start))
        return "识别中… 已等待 \(secs) 秒"
    }

    private func chipBackground(_ cat: Category) -> Color {
        if categoryName == cat.name { return Theme.accent }
        if highlightCategory { return Theme.highlight(scheme) }
        return Theme.card(scheme)
    }

    private func toggleButton(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(selected ? Theme.accent : Color.clear)
                .foregroundStyle(selected ? Color.white : Theme.muted(scheme))
                .clipShape(Capsule())
        }
    }

    private func addCategory() {
        let name = newCategoryName.trimmingCharacters(in: .whitespaces)
        newCategoryName = ""
        guard !name.isEmpty else { return }
        if visibleCategories.contains(where: { $0.name == name }) {
            categoryName = name
            return
        }
        let palette = ["#F59E6C", "#5B9BD5", "#E87FA1", "#7FB069", "#B388EB", "#4ECDC4", "#F2C14E"]
        let hex = palette[visibleCategories.count % palette.count]
        context.insert(Category(name: name, isIncome: isIncome, colorHex: hex, sortOrder: 100 + visibleCategories.count))
        try? context.save()
        categoryName = name
    }

    private func recognizeClipboard() {
        guard UIPasteboard.general.hasImages, let image = UIPasteboard.general.image else {
            alertMessage = "剪贴板里没有图片，先截一张付款截图再试"
            return
        }
        Task { await recognize(image: image) }
    }

    @MainActor
    private func recognize(image: UIImage) async {
        recognizing = true
        recognizeStart = Date()
        let result = await OCR.recognize(image: image)
        recognizing = false
        recognizeStart = nil
        if let cents = result.amountCents {
            amountText = Money.text(cents: cents)
            highlightAmount = result.amountUncertain
        } else {
            alertMessage = "没识别到金额，请手动填写"
            highlightAmount = true
        }
        if let cat = result.categoryName {
            if visibleCategories.contains(where: { $0.name == cat }) {
                categoryName = cat
            }
            highlightCategory = result.categoryUncertain
        }
        if let n = result.note, note.isEmpty {
            note = n
        }
        if let d = result.date {
            date = d
        }
    }

    private func save() {
        guard let cents = Money.parseCents(amountText) else { return }
        if let editing {
            editing.amountCents = cents
            editing.isIncome = isIncome
            editing.categoryName = categoryName
            editing.date = date
            editing.note = note
        } else {
            context.insert(Transaction(
                amountCents: cents,
                isIncome: isIncome,
                categoryName: categoryName,
                date: date,
                note: note
            ))
        }
        try? context.save()
        dismiss()
    }
}
