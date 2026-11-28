import Foundation

struct AppLimit: Codable, Equatable, Identifiable {
    // A changed threshold gets a new event identity so late callbacks cannot reblock the app.
    var id = UUID()
    let token: Data
    let minutes: Int
    var alias: String

    var warningSeconds: Int { min(60, minutes * 60 / 4) }
    var noticeName: String { alias.isEmpty ? "设限应用" : alias }
}

enum LimitSignal: String, Codable {
    case warning, exhausted
}

struct LimitRecord: Codable, Equatable {
    let ruleID: UUID
    let signal: LimitSignal
    let date: Date
}

struct LimitLedger: Codable, Equatable {
    var rules: [AppLimit] = []
    // The system may call the monitor before startMonitoring returns.
    var staged: [AppLimit]?
    var day = ""
    var warned: Set<UUID> = []
    var blocked: Set<UUID> = []
    var lastRecord: LimitRecord?

    mutating func updateDay(at date: Date, calendar: Calendar = .autoupdatingCurrent) {
        let parts = calendar.dateComponents([.era, .year, .month, .day], from: date)
        let key = "\(parts.era ?? 0)-\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
        guard key != day else { return }
        day = key
        warned.removeAll()
        blocked.removeAll()
        lastRecord = nil
    }

    func replacing(tokens: [Data], minutes: Int, alias: String?) throws -> [AppLimit] {
        guard (1...1440).contains(minutes), !tokens.isEmpty else { throw LimitError.invalidLimit }
        var result = rules
        for token in Set(tokens) {
            let index = result.firstIndex { $0.token == token }
            let previous = index.map { result[$0] }
            let name = alias ?? previous?.alias ?? ""
            if var existing = previous, existing.minutes == minutes, let index {
                existing.alias = name
                result[index] = existing
            } else {
                let rule = AppLimit(token: token, minutes: minutes, alias: name)
                if let index { result[index] = rule } else { result.append(rule) }
            }
        }
        guard result.count <= 50 else { throw LimitError.tooManyApplications }
        return result
    }

    mutating func stage(_ next: [AppLimit]) {
        staged = next
        for rule in next {
            if let old = rules.first(where: { $0.token == rule.token }),
               blocked.contains(old.id), rule.minutes <= old.minutes {
                blocked.insert(rule.id)
            }
        }
    }

    mutating func finish(commit: Bool) {
        if commit, let staged { rules = staged }
        staged = nil
        let ids = Set(rules.map(\.id))
        blocked.formIntersection(ids)
        warned.formIntersection(ids)
        if let lastRecord, !ids.contains(lastRecord.ruleID) { self.lastRecord = nil }
    }

    var shieldedTokens: Set<Data> {
        Set((rules + (staged ?? [])).filter { blocked.contains($0.id) }.map(\.token))
    }

    mutating func accept(_ signal: LimitSignal, id: UUID, at date: Date,
                         calendar: Calendar = .autoupdatingCurrent) -> AppLimit? {
        updateDay(at: date, calendar: calendar)
        guard let rule = (rules + (staged ?? [])).first(where: { $0.id == id }),
              !blocked.contains(id) else { return nil }
        let seconds = rule.minutes * 60 - (signal == .warning ? rule.warningSeconds : 0)
        // A delayed callback from yesterday cannot represent more usage than today has elapsed.
        guard date.timeIntervalSince(calendar.startOfDay(for: date)) + 1 >= Double(seconds) else { return nil }
        switch signal {
        case .warning:
            guard warned.insert(id).inserted else { return nil }
        case .exhausted:
            blocked.insert(id)
        }
        lastRecord = LimitRecord(ruleID: id, signal: signal, date: date)
        return rule
    }
}

enum LimitError: LocalizedError {
    case invalidLimit, tooManyApplications, groupUnavailable, cannotLock, ownApplication, unauthorized

    var errorDescription: String? {
        switch self {
        case .invalidLimit: return "请选择具体应用，并输入 1 到 1440 之间的整分钟。"
        case .tooManyApplications: return "最多可同时为 50 个应用设限。"
        case .groupUnavailable: return "无法访问共享限额。请检查主应用和监测扩展的 App Group 签名配置。"
        case .cannotLock: return "暂时无法读写限额，请稍后重试。"
        case .ownApplication: return "请选择「应用限时」以外的应用，以便随时管理限额。"
        case .unauthorized: return "请先允许访问「屏幕使用时间」。"
        }
    }
}
