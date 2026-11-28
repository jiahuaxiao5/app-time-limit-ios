import FamilyControls
import ManagedSettings
import SwiftUI

@MainActor
struct LimitEditor: View {
    @EnvironmentObject private var model: LimitsModel
    @Environment(\.dismiss) private var dismiss
    let rule: AppLimit?
    @State private var selection = FamilyActivitySelection()
    @State private var picking = false
    @State private var minutes: String
    @State private var alias: String
    @State private var confirmingRemoval = false

    init(rule: AppLimit?) {
        self.rule = rule
        _minutes = State(initialValue: rule.map { String($0.minutes) } ?? "30")
        _alias = State(initialValue: rule?.alias ?? "")
    }

    private var apps: Set<ApplicationToken> {
        if let rule {
            guard let token = try? LimitStore.token(rule.token) else { return [] }
            return [token]
        }
        return selection.applicationTokens
    }

    private var hasGroups: Bool { !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("应用") {
                    if rule == nil {
                        Button(apps.isEmpty ? "选择应用" : "重新选择（\(apps.count) 个）") { picking = true }
                    }
                    ForEach(Array(apps), id: \.self) { token in Label(token) }
                    if hasGroups { Text("请展开分类，逐个勾选要设限的应用。").foregroundStyle(.orange) }
                }
                Section {
                    TextField("1–1440 分钟", text: $minutes).keyboardType(.numberPad)
                        .accessibilityLabel("每日限额，单位为分钟")
                    HStack {
                        ForEach([15, 30, 60, 120], id: \.self) { value in
                            Button("\(value)") { minutes = String(value) }
                                .buttonStyle(.bordered).frame(maxWidth: .infinity)
                        }
                    }
                } header: { Text("每天可用分钟数") } footer: {
                    Text("计入今天已用的时间，每个应用单独计时，按本地日期恢复。")
                }
                if apps.count == 1 {
                    Section {
                        TextField("例如：短视频", text: $alias)
                    } header: { Text("通知中使用的名称（选填）") }
                }
                if rule != nil {
                    Button("取消这个应用的限时", role: .destructive) { confirmingRemoval = true }
                }
            }
            .navigationTitle(rule == nil ? "添加限额" : "编辑限额").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard let amount = Int(minutes) else { return }
                        let name = apps.count == 1 ? alias.trimmingCharacters(in: .whitespacesAndNewlines) : nil
                        Task { if await model.save(tokens: apps, minutes: amount, alias: name) { dismiss() } }
                    }.disabled(apps.isEmpty || hasGroups || !(1...1440).contains(Int(minutes) ?? 0) || model.working)
                }
            }
            .familyActivityPicker(isPresented: $picking, selection: $selection)
            .confirmationDialog("取消后即可继续使用这个应用。", isPresented: $confirmingRemoval, titleVisibility: .visible) {
                Button("取消限时", role: .destructive) {
                    if let rule { Task { if await model.remove(rule.id) { dismiss() } } }
                }
                Button("保留限时", role: .cancel) {}
            }
            .alert("应用限时", isPresented: Binding(get: { model.message != nil },
                        set: { if !$0 { model.message = nil } })) {
                Button("好") { model.message = nil }
            } message: { Text(model.message ?? "") }
        }
    }
}
