import DeviceActivity
import Foundation
import OSLog

final class LimitMonitor: DeviceActivityMonitor {
    private let log = Logger(subsystem: "localtime.applimit", category: "monitor")

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        reconcile(activity)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        reconcile(activity)
    }

    private func reconcile(_ activity: DeviceActivityName) {
        guard activity == .dailyLimits else { return }
        do {
            try LimitStore.transaction(forceShield: true) { _ in }
        } catch {
            log.error("Could not reconcile daily limits: \(error.localizedDescription, privacy: .public)")
        }
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        guard activity == .dailyLimits, let (signal, id) = event.limitEvent else { return }
        do {
            let rule = try LimitStore.transaction(forceShield: signal == .exhausted) { $0.accept(signal, id: id, at: Date()) }
            if let rule { LimitNotices.post(signal, rule: rule) }
        } catch {
            log.error("Could not apply daily limit: \(error.localizedDescription, privacy: .public)")
        }
    }
}
