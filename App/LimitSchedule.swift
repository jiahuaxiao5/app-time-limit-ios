import DeviceActivity
import Foundation

struct MonitorSnapshot {
    let state: LimitLedger
    let registered: Bool
}

actor LimitSchedule {
    private let center = DeviceActivityCenter()
    private let daily = DeviceActivitySchedule(intervalStart: DateComponents(hour: 0, minute: 0),
                                               intervalEnd: DateComponents(hour: 23, minute: 59, second: 59),
                                               repeats: true)

    func refresh(repair: Bool) throws -> MonitorSnapshot {
        var state = try LimitStore.transaction(forceShield: repair) { $0 }
        if let staged = state.staged, repair {
            state = try complete(staged, previous: state.rules)
        } else if repair {
            try install(state.rules)
        }
        return MonitorSnapshot(state: state, registered: !state.rules.isEmpty && matches(state.rules))
    }

    func set(tokens: [Data], minutes: Int, alias: String?) throws -> MonitorSnapshot {
        try update { try $0.replacing(tokens: tokens, minutes: minutes, alias: alias) }
    }

    func remove(_ id: UUID) throws -> MonitorSnapshot {
        try update { $0.rules.filter { $0.id != id } }
    }

    func suspend() throws -> LimitLedger {
        if center.activities.contains(.dailyLimits) { center.stopMonitoring([.dailyLimits]) }
        return try LimitStore.transaction(forceShield: true) { state in
            state.finish(commit: false)
            state.blocked.removeAll()
            state.warned.removeAll()
            return state
        }
    }

    private func update(_ change: (LimitLedger) throws -> [AppLimit]) throws -> MonitorSnapshot {
        let (old, next) = try LimitStore.transaction { state in
            let next = try change(state)
            state.stage(next)
            return (state.rules, next)
        }
        let state = try complete(next, previous: old)
        return MonitorSnapshot(state: state, registered: !next.isEmpty && matches(next))
    }

    private func complete(_ next: [AppLimit], previous: [AppLimit]) throws -> LimitLedger {
        do {
            try install(next)
        } catch {
            let original = error
            try LimitStore.transaction(forceShield: true) { $0.finish(commit: false) }
            LimitNotices.clear(next.filter { rule in !previous.contains(where: { $0.id == rule.id }) })
            try install(previous)
            throw original
        }
        let state = try LimitStore.transaction(forceShield: true) { state in
            state.finish(commit: true)
            return state
        }
        LimitNotices.clear(previous.filter { rule in !next.contains(where: { $0.id == rule.id }) })
        return state
    }

    private func matches(_ rules: [AppLimit]) -> Bool {
        let installed = center.activities.contains(.dailyLimits)
        if rules.isEmpty { return !installed }
        guard installed else { return false }
        let keys = rules.flatMap { rule in
            [DeviceActivityEvent.Name(.warning, rule: rule.id), .init(.exhausted, rule: rule.id)]
        }
        return Set(center.events(for: .dailyLimits).keys) == Set(keys)
    }

    private func install(_ rules: [AppLimit]) throws {
        guard !matches(rules) else { return }
        if rules.isEmpty {
            center.stopMonitoring([.dailyLimits])
            return
        }
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        for rule in rules {
            let token = try LimitStore.token(rule.token)
            let seconds = rule.minutes * 60 - rule.warningSeconds
            events[.init(.warning, rule: rule.id)] = DeviceActivityEvent(applications: [token],
                threshold: DateComponents(minute: seconds / 60, second: seconds % 60), includesPastActivity: true)
            events[.init(.exhausted, rule: rule.id)] = DeviceActivityEvent(applications: [token],
                threshold: DateComponents(minute: rule.minutes), includesPastActivity: true)
        }
        // One recurring schedule with independent events. Replacing its event map preserves today's usage.
        try center.startMonitoring(.dailyLimits, during: daily, events: events)
    }
}
