import DeviceActivity
import Foundation

extension DeviceActivityName {
    static let dailyLimits = Self("localtime.daily")
}

extension DeviceActivityEvent.Name {
    init(_ signal: LimitSignal, rule: UUID) { self.init("\(signal.rawValue).\(rule.uuidString)") }

    var limitEvent: (LimitSignal, UUID)? {
        let parts = rawValue.split(separator: ".", maxSplits: 1)
        guard parts.count == 2, let kind = LimitSignal(rawValue: String(parts[0])),
              let id = UUID(uuidString: String(parts[1])) else { return nil }
        return (kind, id)
    }
}
