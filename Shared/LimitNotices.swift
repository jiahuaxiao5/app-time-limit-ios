import Foundation
import UserNotifications

enum LimitNotices {
    static let statusID = "daily.monitor.status"

    static func status(count: Int) {
        let content = UNMutableNotificationContent()
        content.title = "应用限时 · 运行状态"
        content.body = count == 0 ? "当前没有设限的应用" : "正在监测 \(count) 个设限应用"
        content.interruptionLevel = .passive
        send(statusID, content)
    }

    static func post(_ signal: LimitSignal, rule: AppLimit) {
        let content = UNMutableNotificationContent()
        content.threadIdentifier = "daily.limit.alerts"
        content.sound = .default
        switch signal {
        case .warning:
            content.title = "今日额度即将用完"
            content.body = "\(rule.noticeName) 的每日限额为 \(rule.minutes) 分钟，即将到时。"
        case .exhausted:
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id(.warning, rule)])
            content.title = "今日额度已用完"
            content.body = "\(rule.noticeName) 已达到 \(rule.minutes) 分钟限额，明天恢复。"
        }
        send(id(signal, rule), content)
    }

    static func clear(_ rules: [AppLimit]) {
        let ids = rules.flatMap { [id(.warning, $0), id(.exhausted, $0)] }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    private static func id(_ signal: LimitSignal, _ rule: AppLimit) -> String {
        "daily.\(rule.id.uuidString).\(signal.rawValue)"
    }

    private static func send(_ id: String, _ content: UNMutableNotificationContent) {
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil),
                                              withCompletionHandler: nil)
    }
}
