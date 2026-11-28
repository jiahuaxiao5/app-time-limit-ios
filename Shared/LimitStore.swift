import Darwin
import FamilyControls
import Foundation
import ManagedSettings

enum LimitStore {
    private static let shield = ManagedSettingsStore(named: .init("DailyAppLimits"))

    static func encode(_ token: ApplicationToken) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(token)
    }

    static func token(_ data: Data) throws -> ApplicationToken {
        try JSONDecoder().decode(ApplicationToken.self, from: data)
    }

    // Serialize both the file and the shared system shield across the app and its extensions.
    // DeviceActivityCenter is called outside this lock; it can wake the monitor synchronously.
    static func transaction<T>(forceShield: Bool = false,
                               _ change: (inout LimitLedger) throws -> T) throws -> T {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "LimitsAppGroup") as? String,
              let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { throw LimitError.groupUnavailable }
        let lock = open(dir.appendingPathComponent("rules.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard lock >= 0 else { throw LimitError.cannotLock }
        defer { close(lock) }
        while flock(lock, LOCK_EX) != 0 {
            if errno != EINTR { throw LimitError.cannotLock }
        }
        defer { flock(lock, LOCK_UN) }
        let url = dir.appendingPathComponent("daily-limits-v1.json")
        var ledger: LimitLedger
        do {
            ledger = try JSONDecoder().decode(LimitLedger.self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            ledger = LimitLedger()
        }
        let original = ledger
        ledger.updateDay(at: Date())
        let result = try change(&ledger)
        let updateShield = forceShield || ledger.shieldedTokens != original.shieldedTokens
        let applications = updateShield ? try Set(ledger.shieldedTokens.map(token)) : []
        if ledger != original {
            try JSONEncoder().encode(ledger).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        if updateShield { shield.shield.applications = applications.isEmpty ? nil : applications }
        return result
    }
}
