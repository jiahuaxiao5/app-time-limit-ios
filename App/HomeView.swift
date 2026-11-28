import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI

private let forest = Color(red: 0.07, green: 0.18, blue: 0.16)
private let mint = Color(red: 0.75, green: 0.94, blue: 0.79)

@MainActor
struct HomeView: View {
    @EnvironmentObject private var model: LimitsModel
    @Environment(\.scenePhase) private var phase
    @State private var onlyLimited = false
    @State private var reportRefresh = UUID()
    @State private var editor: EditorChoice?

    var body: some View {
        TabView {
            NavigationStack {
                VStack(alignment: .leading, spacing: 14) {
                    statusCard
                    if model.authorized {
                        Picker("报告范围", selection: $onlyLimited) {
                            Text("全部应用").tag(false)
                            Text("已设限").tag(true)
                        }.pickerStyle(.segmented)
                        if onlyLimited && limitedTokens.isEmpty {
                            emptyRules
                        } else {
                            DeviceActivityReport(.todayRanking, filter: reportFilter)
                                .id(reportRefresh)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    } else {
                        Text("允许屏幕使用时间后，可以查看今天的用量，并为应用单独设置限额。")
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
                .padding(.horizontal)
                .navigationTitle("今天")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            reportRefresh = UUID()
                            Task { await model.refresh(repair: true) }
                        } label: { Label("刷新用量", systemImage: "arrow.clockwise") }
                    }
                }
            }.tabItem { Label("今天", systemImage: "chart.bar.fill") }
            NavigationStack {
                List {
                    Section("每日限额") {
                        if model.state.rules.isEmpty { Text("尚未设置限额").foregroundStyle(.secondary) }
                        ForEach(model.state.rules) { rule in
                            Button { editor = EditorChoice(rule: rule) } label: {
                                HStack {
                                    if let token = try? LimitStore.token(rule.token) {
                                        Label(token).foregroundStyle(.primary)
                                    } else { Text(rule.noticeName) }
                                    Spacer()
                                    VStack(alignment: .trailing) {
                                        Text("\(rule.minutes) 分钟").monospacedDigit()
                                        if model.state.blocked.contains(rule.id) {
                                            Text("今日已用完").font(.caption).foregroundStyle(.orange)
                                        }
                                    }
                                }
                            }.disabled(!model.authorized)
                        }
                        Button { editor = EditorChoice(rule: nil) } label: {
                            Label("添加应用限额", systemImage: "plus.circle.fill")
                        }.disabled(!model.authorized)
                    }
                    Section("权限与提醒") {
                        if model.authorized {
                            Label("屏幕使用时间已授权", systemImage: "checkmark.circle")
                        } else {
                            Button("开启屏幕使用时间") { Task { await model.authorize() } }
                        }
                        Button(model.canNotify ? "通知设置" : "开启通知") { Task { await model.notificationSettings() } }
                        if model.authorized && !model.registered && !model.state.rules.isEmpty {
                            Button("恢复监测") { Task { await model.refresh(repair: true) } }
                        }
                    }
                    if let event = model.state.lastRecord,
                       let rule = model.state.rules.first(where: { $0.id == event.ruleID }) {
                        Section("最近记录") {
                            if let token = try? LimitStore.token(rule.token) { Label(token) }
                            LabeledContent(event.signal == .exhausted ? "已触发系统拦截" : "即将用完额度") {
                                Text(event.date, style: .time)
                            }
                        }
                    }
                }
                .navigationTitle("限额")
                .refreshable { await model.refresh(repair: true) }
            }.tabItem { Label("限额", systemImage: "hourglass") }
        }
        .tint(Color(red: 0.18, green: 0.48, blue: 0.37))
        .sheet(item: $editor) { LimitEditor(rule: $0.rule).environmentObject(model) }
        .alert("应用限时", isPresented: Binding(get: { model.message != nil && editor == nil },
                    set: { if !$0 { model.message = nil } })) {
            Button("好") { model.message = nil }
        } message: { Text(model.message ?? "") }
        .task(id: phase) {
            guard phase == .active else { return }
            reportRefresh = UUID()
            await model.refresh(repair: true)
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                await model.refresh(repair: false)
            }
        }
    }

    private var reportFilter: DeviceActivityFilter {
        let day = Calendar.autoupdatingCurrent.dateInterval(of: .day, for: model.today)
            ?? DateInterval(start: model.today, duration: 86400)
        return DeviceActivityFilter(segment: .daily(during: day), applications: onlyLimited ? limitedTokens : [])
    }

    private var limitedTokens: Set<ApplicationToken> {
        Set(model.state.rules.compactMap { try? LimitStore.token($0.token) })
    }

    private var emptyRules: some View {
        VStack(spacing: 12) {
            Text(model.state.rules.isEmpty ? "还没有设限的应用" : "请重新选择设限应用").foregroundStyle(.secondary)
            Button("设置每日限额") { editor = EditorChoice(rule: nil) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model.statusText).font(.headline)
                Spacer()
                Image(systemName: "clock").font(.title2)
            }
            HStack(spacing: 20) {
                Text("已设限 \(model.state.rules.count)")
                Text("今日已拦截 \(model.state.blocked.intersection(Set(model.state.rules.map(\.id))).count)")
            }.font(.subheadline).monospacedDigit()
            if !model.authorized {
                Button("授权屏幕使用时间") { Task { await model.authorize() } }
                    .buttonStyle(.borderedProminent).tint(mint).foregroundStyle(forest).disabled(model.working)
            } else if !model.canNotify {
                Button("开启通知") { Task { await model.notificationSettings() } }.foregroundStyle(mint)
            } else {
                Button("设置每日限额") { editor = EditorChoice(rule: nil) }.foregroundStyle(mint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(18)
        .foregroundStyle(.white).background(forest, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct EditorChoice: Identifiable {
    let id = UUID()
    let rule: AppLimit?
}
