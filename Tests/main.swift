import Foundation

// This exercises the production ledger without requiring Screen Time authorization.
func check(_ condition: @autoclosure () -> Bool, _ message: String, line: UInt = #line) {
    precondition(condition(), "Line \(line): \(message)")
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
let noon = calendar.date(from: DateComponents(year: 2025, month: 5, day: 12, hour: 12))!
let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: noon))!
let a = Data([1]), b = Data([2])
var ledger = LimitLedger()
ledger.updateDay(at: noon, calendar: calendar)
let initial = try ledger.replacing(tokens: [a, b], minutes: 1, alias: nil)
ledger.stage(initial)
ledger.finish(commit: true)
let first = initial.first { $0.token == a }!
let other = initial.first { $0.token == b }!
check(first.warningSeconds == 15, "one-minute warning threshold")
check(ledger.accept(.warning, id: first.id, at: noon, calendar: calendar) != nil, "first warning")
check(ledger.accept(.warning, id: first.id, at: noon, calendar: calendar) == nil, "duplicate warning")
check(ledger.shieldedTokens.isEmpty, "warning must leave the app usable")
check(ledger.accept(.exhausted, id: first.id, at: noon, calendar: calendar) != nil, "expiry")
check(ledger.shieldedTokens == [a], "only the exhausted app is blocked")
check(ledger.accept(.warning, id: first.id, at: noon, calendar: calendar) == nil, "late warning")
check(ledger.accept(.exhausted, id: first.id, at: noon, calendar: calendar) == nil, "duplicate expiry")

var reopened = try JSONDecoder().decode(LimitLedger.self, from: JSONEncoder().encode(ledger))
check(reopened.shieldedTokens == [a], "reopen cannot clear an exhausted app")
let raised = try reopened.replacing(tokens: [a], minutes: 30, alias: "聊天")
let newFirst = raised.first { $0.token == a }!
reopened.stage(raised)
check(reopened.shieldedTokens == [a], "keep old shield until new schedule is installed")
reopened.finish(commit: true)
check(reopened.shieldedTokens.isEmpty, "raising a limit releases the old shield")
check(reopened.accept(.exhausted, id: first.id, at: noon, calendar: calendar) == nil, "obsolete callback")
check(reopened.accept(.exhausted, id: newFirst.id, at: noon, calendar: calendar) != nil, "new threshold")
let lowered = try reopened.replacing(tokens: [a], minutes: 2, alias: nil)
reopened.stage(lowered)
reopened.finish(commit: true)
check(reopened.shieldedTokens == [a], "lowering an exhausted limit preserves the shield")
check(reopened.rules.first(where: { $0.token == a })?.alias == "聊天", "preserve notification label")
reopened.stage(reopened.rules.filter { $0.token != a })
reopened.finish(commit: true)
check(reopened.shieldedTokens.isEmpty, "removing one limit releases it")
check(reopened.rules.map(\.id) == [other.id], "other app's rule is preserved")

let changed = try ledger.replacing(tokens: [b], minutes: 4, alias: nil)
let pending = changed.first { $0.token == b }!
ledger.stage(changed)
check(ledger.accept(.exhausted, id: pending.id, at: noon, calendar: calendar) != nil, "early OS callback")
var recovered = try JSONDecoder().decode(LimitLedger.self, from: JSONEncoder().encode(ledger))
recovered.finish(commit: true)
check(recovered.shieldedTokens == [a, b], "commit after interruption retains early callback")
ledger.finish(commit: false)
check(ledger.rules == initial && ledger.shieldedTokens == [a], "rollback retains prior protection")
ledger.updateDay(at: noon, calendar: calendar)
check(ledger.shieldedTokens == [a], "duplicate interval start must not unlock the same day")
ledger.updateDay(at: midnight, calendar: calendar)
check(ledger.shieldedTokens.isEmpty && ledger.warned.isEmpty && ledger.rules == initial, "local midnight reset")
check(ledger.accept(.exhausted, id: first.id, at: midnight, calendar: calendar) == nil, "yesterday's late callback")
check(ledger.accept(.exhausted, id: first.id, at: midnight.addingTimeInterval(61), calendar: calendar) != nil, "new day's quota")
for minutes in [0, 1441] {
    do { _ = try ledger.replacing(tokens: [a], minutes: minutes, alias: nil); fatalError("accepted invalid limit") }
    catch LimitError.invalidLimit {}
}
let aliasOnly = try ledger.replacing(tokens: [a], minutes: 1, alias: "阅读")
check(aliasOnly.first(where: { $0.token == a })?.id == first.id, "renaming does not reset usage")
let many = (3...55).map { Data([UInt8($0)]) }
do { _ = try ledger.replacing(tokens: many, minutes: 20, alias: nil); fatalError("shield capacity exceeded") }
catch LimitError.tooManyApplications {}
print("Daily limit regression checks passed.")
