import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI

@main
struct TodayReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        TodayScene { RankingView(rows: $0) }
    }
}

private enum ReportID: Hashable {
    case token(ApplicationToken), bundle(String), name(String)
}

private struct UsageRow: Identifiable {
    let id: ReportID
    let token: ApplicationToken?
    let name: String
    var seconds: TimeInterval
}

private struct TodayScene: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .todayRanking
    let content: ([UsageRow]) -> RankingView

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> [UsageRow] {
        var rows: [ReportID: UsageRow] = [:]
        for await device in data {
            for await segment in device.activitySegments {
                for await category in segment.categories {
                    for await usage in category.applications {
                        let app = usage.application
                        guard usage.totalActivityDuration > 0 else { continue }
                        let id: ReportID
                        if let token = app.token { id = .token(token) }
                        else if let bundle = app.bundleIdentifier { id = .bundle(bundle) }
                        else if let name = app.localizedDisplayName { id = .name(name) }
                        else { continue }
                        let initial = UsageRow(id: id, token: app.token,
                                               name: app.localizedDisplayName ?? app.bundleIdentifier ?? "应用", seconds: 0)
                        rows[id, default: initial].seconds += usage.totalActivityDuration
                    }
                }
            }
        }
        return rows.values.sorted {
            if $0.seconds == $1.seconds { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return $0.seconds > $1.seconds
        }
    }
}

private struct RankingView: View {
    let rows: [UsageRow]
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("今日使用时长").font(.headline)
            if rows.isEmpty {
                Text("屏幕使用时间暂未提供今天的应用记录。").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
            } else {
                TextField("搜索应用", text: $search).textFieldStyle(.roundedBorder)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        let matches = rows.filter { search.isEmpty || $0.name.localizedStandardContains(search) }
                        if matches.isEmpty { Text("没有匹配的应用").foregroundStyle(.secondary).padding(.vertical) }
                        ForEach(matches) { row in
                            HStack(spacing: 12) {
                                if let token = row.token { Label(token).lineLimit(1) }
                                else { Text(row.name).lineLimit(1) }
                                Spacer()
                                Text(duration(row.seconds)).monospacedDigit().foregroundStyle(.secondary)
                            }.padding(.vertical, 11)
                            Divider()
                        }
                    }
                }
            }
        }.padding(.top, 4)
    }

    private func duration(_ seconds: TimeInterval) -> String {
        let value = Int(seconds)
        if value < 60 { return "\(max(value, 1)) 秒" }
        if value < 3600 { return "\(value / 60) 分 \(value % 60) 秒" }
        return "\(value / 3600) 小时 \(value % 3600 / 60) 分"
    }
}
