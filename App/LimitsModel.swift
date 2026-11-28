import FamilyControls
import ManagedSettings
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class LimitsModel: ObservableObject {
    @Published private(set) var state = LimitLedger()
    @Published private(set) var authorized = false
    @Published private(set) var registered = false
    @Published private(set) var notificationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var working = false
    @Published private(set) var today = Calendar.current.startOfDay(for: Date())
    @Published var message: String?
    private let scheduler = LimitSchedule()
    private let notifications = UNUserNotificationCenter.current()
    private let statusKey = "lastPostedMonitorCount"

    var statusText: String {
        if !authorized { return "等待屏幕使用时间授权" }
        if state.rules.isEmpty { return "尚未设置限额" }
        return registered ? "限时已开启" : "监测待恢复"
    }

    var canNotify: Bool {
        [.authorized, .provisional, .ephemeral].contains(notificationStatus)
    }

    func refresh(repair: Bool) async {
        guard !working else { return }
        working = true
        defer { working = false }
        await readState(repair: repair)
    }

    private func readState(repair: Bool) async {
        let authorization = AuthorizationCenter.shared.authorizationStatus
        let previouslyAuthorized = authorized
        authorized = authorization == .approved
        today = Calendar.autoupdatingCurrent.startOfDay(for: Date())
        notificationStatus = await notifications.notificationSettings().authorizationStatus
        do {
            if authorized {
                let snapshot = try await scheduler.refresh(repair: repair)
                state = snapshot.state
                registered = snapshot.registered
            } else {
                registered = false
                if authorization == .denied && (repair || previouslyAuthorized) {
                    state = try await scheduler.suspend()
                    notifications.removeDeliveredNotifications(withIdentifiers: [LimitNotices.statusID])
                } else {
                    state = try LimitStore.transaction { $0 }
                }
            }
            updateStatusNotice()
        } catch {
            registered = false
            message = error.localizedDescription
        }
    }

    func authorize() async {
        guard !working else { return }
        if AuthorizationCenter.shared.authorizationStatus == .denied,
           let settings = URL(string: UIApplication.openSettingsURLString) {
            await UIApplication.shared.open(settings)
            return
        }
        working = true
        defer { working = false }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            if await notifications.notificationSettings().authorizationStatus == .notDetermined {
                _ = try? await notifications.requestAuthorization(options: [.alert, .sound])
            }
            await readState(repair: true)
        } catch {
            message = "未取得屏幕使用时间授权。\n" + error.localizedDescription
        }
    }

    func notificationSettings() async {
        do {
            if await notifications.notificationSettings().authorizationStatus == .notDetermined {
                _ = try await notifications.requestAuthorization(options: [.alert, .sound])
                notificationStatus = await notifications.notificationSettings().authorizationStatus
                updateStatusNotice()
            } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                await UIApplication.shared.open(url)
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func save(tokens: Set<ApplicationToken>, minutes: Int, alias: String?) async -> Bool {
        await edit {
            if let identifier = Bundle.main.bundleIdentifier,
               let own = ManagedSettings.Application(bundleIdentifier: identifier).token, tokens.contains(own) {
                throw LimitError.ownApplication
            }
            let data = try tokens.map(LimitStore.encode)
            return try await scheduler.set(tokens: data, minutes: minutes, alias: alias)
        }
    }

    func remove(_ id: UUID) async -> Bool {
        await edit { try await scheduler.remove(id) }
    }

    private func edit(_ operation: () async throws -> MonitorSnapshot) async -> Bool {
        guard !working else { return false }
        guard AuthorizationCenter.shared.authorizationStatus == .approved else {
            message = LimitError.unauthorized.localizedDescription
            return false
        }
        working = true
        defer { working = false }
        do {
            let snapshot = try await operation()
            state = snapshot.state
            registered = snapshot.registered
            updateStatusNotice()
            return true
        } catch {
            let detail = error.localizedDescription
            await readState(repair: false)
            message = "限额未能保存。\n" + detail
            return false
        }
    }

    private func updateStatusNotice() {
        let defaults = UserDefaults.standard
        guard authorized, canNotify, registered || state.rules.isEmpty else {
            defaults.removeObject(forKey: statusKey)
            return
        }
        let count = state.rules.count
        if (defaults.object(forKey: statusKey) as? Int) != count {
            LimitNotices.status(count: count)
            defaults.set(count, forKey: statusKey)
        }
    }
}
