import Foundation
import Darwin
@testable import LMonitorCore

var failures: [String] = []
var passedCount = 0

func check(_ condition: Bool, _ name: String) {
    if condition {
        passedCount += 1
    } else {
        failures.append("FAIL: \(name)")
    }
}

func checkEqual<T: Equatable>(_ actual: T, _ expected: T, _ name: String) {
    if actual == expected {
        passedCount += 1
    } else {
        failures.append("FAIL: \(name) (expected \(expected), got \(actual))")
    }
}

let now = Date(timeIntervalSince1970: 1_800_000_000)

// 1. Country & trace parser
checkEqual(Country(rawCode: "us")?.code, "US", "country uppercase")
checkEqual(Country(rawCode: "US")?.flag, "🇺🇸", "US flag")
checkEqual(Country(rawCode: "US")?.renderableFlag, "🇺🇸", "US flag is renderable")
checkEqual(Country(rawCode: "US")?.menuBarSymbol, "🇺🇸", "US menuBarSymbol uses flag")
check(Country(rawCode: "XX")?.renderableFlag == nil, "invalid flag falls back to nil renderableFlag")
checkEqual(Country(rawCode: "XX")?.menuBarSymbol, "XX", "invalid flag menuBarSymbol falls back to ISO code")
checkEqual(Country(rawCode: "DE")?.flag, "🇩🇪", "DE flag")
check(Country(rawCode: "USA") == nil, "reject 3-letter country")
check(Country(rawCode: "12") == nil, "reject numeric country")
let sampleTrace = "fl=123\nh=chatgpt.com\nloc=NL\ntls=TLSv1.3\n"
checkEqual(Country.fromTrace(sampleTrace)?.code, "NL", "parse Cloudflare trace loc")
check(Country.fromTrace("no loc here") == nil, "missing loc returns nil")

// 2. QuotaWindow tones, staleness, standby, balance mode
let freshHealthy = QuotaWindow(id: "a", label: "A", icon: .gemini, remainingPercent: 85, resetsAt: now.addingTimeInterval(3600), measuredAt: now)
checkEqual(freshHealthy.tone(now: now), .healthy, "85% -> healthy")

let freshWarn = QuotaWindow(id: "b", label: "B", icon: .gemini, remainingPercent: 25, resetsAt: now.addingTimeInterval(3600), measuredAt: now)
checkEqual(freshWarn.tone(now: now), .warning, "25% -> warning")

let freshCrit = QuotaWindow(id: "c", label: "C", icon: .gemini, remainingPercent: 8, resetsAt: now.addingTimeInterval(3600), measuredAt: now)
checkEqual(freshCrit.tone(now: now), .critical, "8% -> critical")

let resetPassed = QuotaWindow(id: "d", label: "D", icon: .claude, remainingPercent: 5, resetsAt: now.addingTimeInterval(-10), measuredAt: now)
check(resetPassed.isResetPassed(now: now), "past reset detected")
checkEqual(resetPassed.tone(now: now), .standby, "past reset -> standby")

let explicitStandby = QuotaWindow(id: "d2", label: "D2", icon: .claude, remainingPercent: 100, resetsAt: nil, measuredAt: now, isStandby: true)
check(explicitStandby.isResetPassed(now: now), "standby flag triggers resetPassed")
checkEqual(explicitStandby.tone(now: now), .standby, "standby flag -> standby tone")

let staleWindow = QuotaWindow(id: "e", label: "E", icon: .openai, remainingPercent: 90, resetsAt: now.addingTimeInterval(3600), measuredAt: now.addingTimeInterval(-3600), staleAfter: 1800)
check(staleWindow.isStale(now: now), "old snapshot is stale")
checkEqual(staleWindow.tone(now: now), .unknown, "stale -> unknown")

let balanceWindow = QuotaWindow(id: "ds", label: "DeepSeek", icon: .deepseek, remainingPercent: nil, resetsAt: nil, measuredAt: now, displayValue: "$14.80", explicitTone: .healthy)
check(balanceWindow.isBalanceMode, "balance mode detected")
checkEqual(balanceWindow.tone(now: now), .healthy, "explicit tone respected when fresh")

// 3. TimeFormatting & DateParsers
checkEqual(TimeFormatting.resetCountdown(now.addingTimeInterval(3 * 3600 + 15 * 60 + 20), now: now), "3h 15m", "countdown hours+mins")
checkEqual(TimeFormatting.resetCountdown(now.addingTimeInterval(4 * 86400 + 20 * 3600 + 60), now: now), "4d 20h", "countdown days+hours")
checkEqual(TimeFormatting.resetCountdown(now.addingTimeInterval(45), now: now), "<1m", "countdown sub-minute")
checkEqual(TimeFormatting.resetCountdown(now.addingTimeInterval(0.4), now: now), "<1m", "countdown sub-second future stays <1m")
checkEqual(TimeFormatting.age(now.addingTimeInterval(-180), now: now), "3m", "age 3m")
check(DateParsers.parseISO8601("2026-12-05T21:50:00.041549+00:00") != nil, "ISO8601 6-digit microseconds")
check(DateParsers.parseISO8601("2026-12-05T21:50:00Z") != nil, "ISO8601 plain Z")
check(DateParsers.sanitizeEpoch(Date(timeIntervalSince1970: 0)) == nil, "epoch 0 sanitized")

// 3b. Natural absolute reset time, summary, full tooltip & L10n language resolution
var utc8Cal = Calendar(identifier: .gregorian)
utc8Cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
let refNow = utc8Cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 15, minute: 48, second: 0))!
let sameDayReset = utc8Cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 18, minute: 30, second: 0))!
let tomorrowReset = utc8Cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9, minute: 0, second: 0))!
let laterReset = utc8Cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 18, minute: 30, second: 0))!
let nextYearReset = utc8Cal.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 8, minute: 15, second: 0))!

checkEqual(TimeFormatting.resetAbsolute(sameDayReset, now: refNow, calendar: utc8Cal, language: .zh), "今天 18:30", "zh today reset")
checkEqual(TimeFormatting.resetAbsolute(tomorrowReset, now: refNow, calendar: utc8Cal, language: .zh), "明天 09:00", "zh tomorrow reset")
checkEqual(TimeFormatting.resetAbsolute(laterReset, now: refNow, calendar: utc8Cal, language: .zh), "12-26 18:30", "zh later date reset")
checkEqual(TimeFormatting.resetAbsolute(nextYearReset, now: refNow, calendar: utc8Cal, language: .zh), "01-02 08:15", "zh cross-year date reset")
checkEqual(TimeFormatting.resetAbsolute(sameDayReset, now: refNow, calendar: utc8Cal, language: .en), "Today 18:30", "en today reset")
checkEqual(TimeFormatting.resetAbsolute(tomorrowReset, now: refNow, calendar: utc8Cal, language: .en), "Tomorrow 09:00", "en tomorrow reset")
checkEqual(TimeFormatting.resetAbsolute(tomorrowReset, now: refNow, calendar: utc8Cal, language: .ru), "Завтра 09:00", "ru tomorrow reset")
check(TimeFormatting.resetAbsolute(refNow.addingTimeInterval(-1), now: refNow, calendar: utc8Cal, language: .zh) == nil, "past resetAbsolute is nil")
check(TimeFormatting.resetAbsolute(nil, now: refNow, calendar: utc8Cal, language: .zh) == nil, "nil resetAbsolute is nil")

checkEqual(TimeFormatting.resetSummary(sameDayReset, now: refNow, calendar: utc8Cal, language: .zh), "2h 42m · 今天 18:30", "zh resetSummary today")
checkEqual(TimeFormatting.resetSummary(tomorrowReset, now: refNow, calendar: utc8Cal, language: .zh), "17h 12m · 明天 09:00", "zh resetSummary tomorrow")
checkEqual(TimeFormatting.resetSummary(laterReset, now: refNow, calendar: utc8Cal, language: .zh), "4d 2h · 12-26 18:30", "zh resetSummary multi-day")
check(TimeFormatting.resetSummary(refNow.addingTimeInterval(-5), now: refNow, calendar: utc8Cal, language: .zh) == nil, "past resetSummary is nil")

checkEqual(TimeFormatting.resetTooltip(laterReset, now: refNow, calendar: utc8Cal, language: .zh), "重置时间：2026-12-26 18:30 (GMT+8)", "zh full resetTooltip with year and tz")
checkEqual(TimeFormatting.resetTooltip(nextYearReset, now: refNow, calendar: utc8Cal, language: .en), "Resets at: 2027-01-02 08:15 (GMT+8)", "en full resetTooltip cross-year")
check(TimeFormatting.resetTooltip(nil, now: refNow, calendar: utc8Cal, language: .zh) == nil, "nil resetTooltip is nil")
check(TimeFormatting.resetTooltip(refNow, now: refNow, calendar: utc8Cal, language: .zh) == nil, "exact expiry resetTooltip is nil")
check(TimeFormatting.resetAbsolute(refNow, now: refNow, calendar: utc8Cal, language: .zh) == nil, "exact expiry resetAbsolute is nil")

let dec31Now = utc8Cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 0, second: 0))!
let jan1Reset = utc8Cal.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 9, minute: 0, second: 0))!
checkEqual(TimeFormatting.resetAbsolute(jan1Reset, now: dec31Now, calendar: utc8Cal, language: .zh), "明天 09:00", "cross-year tomorrow reset")

var istCal = Calendar(identifier: .gregorian)
istCal.timeZone = TimeZone(secondsFromGMT: 5 * 3600 + 1800)!
let istNow = istCal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 12, minute: 0, second: 0))!
let istReset = istCal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 16, minute: 30, second: 0))!
checkEqual(TimeFormatting.resetTooltip(istReset, now: istNow, calendar: istCal, language: .en), "Resets at: 2026-12-22 16:30 (GMT+5:30)", "half-hour timezone tooltip")

checkEqual(L10n.language(override: "zh-Hans", preferredLanguages: ["en-US"]), .zh, "LMONITOR_LANG zh override")
checkEqual(L10n.language(override: "ru", preferredLanguages: ["zh-Hans"]), .ru, "LMONITOR_LANG ru override")
checkEqual(L10n.language(override: "en", preferredLanguages: ["zh-Hans"]), .en, "LMONITOR_LANG en override")
checkEqual(L10n.language(override: nil, preferredLanguages: ["zh-Hans-CN", "en-US"]), .zh, "preferredLanguages zh detection")
checkEqual(L10n.language(override: "", preferredLanguages: ["ru-RU"]), .ru, "preferredLanguages ru detection")
checkEqual(L10n.language(override: nil, preferredLanguages: ["ja-JP"]), .en, "preferredLanguages fallback en")

// 3c. QuotaWindowRow timerText & tooltipText behavior (active, balance mode, expired, stale, combined detail)
let activeRow = QuotaWindow(id: "r-act", label: "Gemini 5h", icon: .gemini, remainingPercent: 80, resetsAt: sameDayReset, measuredAt: refNow)
checkEqual(QuotaWindowRow.timerText(for: activeRow, now: refNow, calendar: utc8Cal, language: .zh), "2h 42m · 今天 18:30", "active row timerText")
checkEqual(QuotaWindowRow.tooltipText(for: activeRow, now: refNow, calendar: utc8Cal, language: .zh), "重置时间：2026-12-22 18:30 (GMT+8)", "active row tooltipText")

let balanceWithReset = QuotaWindow(id: "r-ds", label: "DeepSeek", icon: .deepseek, remainingPercent: nil, resetsAt: sameDayReset, measuredAt: refNow, displayValue: "$14.80", explicitTone: .healthy, detailTooltip: "DeepSeek API balance: $14.80")
check(QuotaWindowRow.timerText(for: balanceWithReset, now: refNow, calendar: utc8Cal, language: .zh) == nil, "balance mode never shows reset timer")
checkEqual(QuotaWindowRow.tooltipText(for: balanceWithReset, now: refNow, calendar: utc8Cal, language: .zh), "DeepSeek API balance: $14.80", "balance mode preserves detail tooltip without reset time")

let balanceNoDetail = QuotaWindow(id: "r-ds2", label: "DeepSeek", icon: .deepseek, remainingPercent: nil, resetsAt: sameDayReset, measuredAt: refNow, displayValue: "$14.80", explicitTone: .healthy)
checkEqual(QuotaWindowRow.tooltipText(for: balanceNoDetail, now: refNow, calendar: utc8Cal, language: .zh), "", "balance mode never fabricates reset tooltip")

let expiredRow = QuotaWindow(id: "r-exp", label: "Claude 5h", icon: .claude, remainingPercent: 10, resetsAt: refNow.addingTimeInterval(-60), measuredAt: refNow)
check(QuotaWindowRow.timerText(for: expiredRow, now: refNow, calendar: utc8Cal, language: .zh) == nil, "expired row hides timerText")
checkEqual(QuotaWindowRow.tooltipText(for: expiredRow, now: refNow, calendar: utc8Cal, language: .zh), L10n.standbyTooltip, "expired row shows standby tooltip")

let staleRow = QuotaWindow(id: "r-stale", label: "Codex 7d", icon: .openai, remainingPercent: 50, resetsAt: laterReset, measuredAt: refNow.addingTimeInterval(-3600), staleAfter: 1800)
check(QuotaWindowRow.timerText(for: staleRow, now: refNow, calendar: utc8Cal, language: .zh) == nil, "stale row hides timerText")
checkEqual(QuotaWindowRow.tooltipText(for: staleRow, now: refNow, calendar: utc8Cal, language: .zh), L10n.snapshotTooltip("1h"), "stale row shows snapshot tooltip")

let blockedRow = QuotaWindow(id: "r-blk", label: "Codex 7d", icon: .openai, remainingPercent: 50, resetsAt: laterReset, measuredAt: refNow, explicitTone: .critical, detailTooltip: "Usage blocked")
checkEqual(QuotaWindowRow.tooltipText(for: blockedRow, now: refNow, calendar: utc8Cal, language: .en), "Usage blocked\nResets at: 2026-12-26 18:30 (GMT+8)", "detail tooltip combines with reset tooltip")

// 4. Antigravity parser (binding min-bucket ignores expired/null, preserves custom group name)
let agyJSON = """
{
  "status": "SUCCESS",
  "command": {
    "name": "usage",
    "data": {
      "groups": [
        {
          "name": "Gemini",
          "buckets": [
            {"id": "g5", "window": "5h", "remaining_fraction": 0.86, "reset_time": "2027-01-20T12:00:00Z"},
            {"id": "g7", "window": "weekly", "remaining_fraction": 0.64, "reset_time": "2027-01-25T12:00:00Z"}
          ]
        },
        {
          "name": "Claude / GPT",
          "buckets": [
            {"id": "c_expired", "window": "5h", "remaining_fraction": 0.0, "reset_time": "2026-01-01T00:00:00Z"},
            {"id": "c7", "window": "weekly", "remaining_fraction": 0.72, "reset_time": "2027-01-25T12:00:00Z"}
          ]
        },
        {
          "name": "Partner Model",
          "buckets": [
            {"id": "p5", "window": "5h", "remaining_fraction": 0.50, "reset_time": "2027-01-20T12:00:00Z"}
          ]
        }
      ]
    }
  }
}
""".data(using: .utf8)!
let agySnap = AntigravityProvider.parse(data: agyJSON, now: now)
checkEqual(agySnap.availability, .ready, "agy parse ready")
checkEqual(agySnap.windows.count, 4, "agy produces 4 windows")
checkEqual(agySnap.windows.first(where: { $0.label == "Claude & GPT" })?.remainingPercent, 72.0, "agy ignores expired bucket when active bucket exists")
checkEqual(agySnap.windows.first(where: { $0.label == "Partner Model" })?.remainingPercent, 50.0, "agy preserves custom group name")
checkEqual(agySnap.windows.first(where: { $0.label == "Gemini 5h" })?.percentFractionDigits, 2, "agy uses 2 decimal places")

let agyPrecise = QuotaWindow(id: "p-agy", label: "Gemini 5h", icon: .gemini, remainingPercent: 89.229822, resetsAt: sameDayReset, measuredAt: refNow, percentFractionDigits: 2)
checkEqual(QuotaWindowRow.valueText(for: agyPrecise, now: refNow), "89.23%", "agy formats percentage to 2 decimals")
let codexInt = QuotaWindow(id: "p-cdx", label: "Codex 5h", icon: .openai, remainingPercent: 85.0, resetsAt: sameDayReset, measuredAt: refNow)
checkEqual(QuotaWindowRow.valueText(for: codexInt, now: refNow), "85%", "codex keeps integer percentage")

// 5. Codex label formatting, window builder, and ordinaryUsageAllowed == false
checkEqual(CodexProvider.formatWindowLabel(minutes: 10080), "Codex 7d", "codex 7d label")
checkEqual(CodexProvider.formatWindowLabel(minutes: 300), "Codex 5h", "codex 5h label")
let codexBlocked = CodexProvider.buildSnapshot(
    result: .init(
        ordinaryUsageAllowed: false,
        rateLimits: .init(
            primary: .init(usedPercent: 20, windowDurationMins: 10080, resetsAt: now.addingTimeInterval(7200).timeIntervalSince1970),
            secondary: nil
        )
    ),
    now: now
)
checkEqual(codexBlocked.windows.first?.tone(now: now), .critical, "codex ordinaryUsageAllowed=false -> critical")

// 6. Claude statusLine cache parser & standby behavior
let claudePayload = ClaudeProvider.CachePayload(
    recordedAt: now.timeIntervalSince1970,
    model: "Claude",
    fiveHour: .init(usedPercentage: 22.0, resetsAt: now.addingTimeInterval(3600).timeIntervalSince1970),
    sevenDay: .init(usedPercentage: 0.0, resetsAt: nil)
)
let claudeSnap = ClaudeProvider.snapshot(from: claudePayload)
checkEqual(claudeSnap.availability, .ready, "claude snapshot ready")
checkEqual(claudeSnap.windows.first(where: { $0.id == "claude-5h" })?.remainingPercent, 78.0, "claude 5h remaining")
checkEqual(claudeSnap.windows.first(where: { $0.id == "claude-7d" })?.isStandby, true, "claude null resets_at + 0% -> standby")

// 7. DeepSeek balance parser (strict validation, USD, CNY, low warning, huge number safety)
let dsUSD = """
{"is_available":true,"balance_infos":[{"currency":"USD","total_balance":"14.80","granted_balance":"2.40","topped_up_balance":"12.40"}]}
""".data(using: .utf8)!
let dsSnap1 = DeepSeekProvider.parse(data: dsUSD, now: now)
checkEqual(dsSnap1.availability, .ready, "deepseek USD ready")
checkEqual(dsSnap1.windows.first?.displayValue, "$14.80", "deepseek USD format")
checkEqual(dsSnap1.windows.first?.tone(now: now), .healthy, "deepseek $14.80 healthy")

let dsLow = """
{"is_available":true,"balance_infos":[{"currency":"USD","total_balance":"2.15","granted_balance":"0.00","topped_up_balance":"2.15"}]}
""".data(using: .utf8)!
let dsSnap2 = DeepSeekProvider.parse(data: dsLow, now: now)
checkEqual(dsSnap2.windows.first?.tone(now: now), .healthy, "deepseek low positive balance stays healthy (no warning)")

let dsCNY = """
{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"110.00","granted_balance":"10.00","topped_up_balance":"100.00"}]}
""".data(using: .utf8)!
let dsSnap3 = DeepSeekProvider.parse(data: dsCNY, now: now)
checkEqual(dsSnap3.windows.first?.displayValue, "¥110", "deepseek CNY >=100 integer format")
checkEqual(dsSnap3.windows.first?.tone(now: now), .healthy, "deepseek ¥110 healthy")

let dsCNYAtThreshold = """
{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"5.00","granted_balance":"0.00","topped_up_balance":"5.00"}]}
""".data(using: .utf8)!
let dsSnap3b = DeepSeekProvider.parse(data: dsCNYAtThreshold, now: now)
checkEqual(dsSnap3b.windows.first?.tone(now: now), .healthy, "deepseek ¥5.00 healthy")

let dsCNYLow = """
{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"4.99","granted_balance":"0.00","topped_up_balance":"4.99"}]}
""".data(using: .utf8)!
let dsSnap3c = DeepSeekProvider.parse(data: dsCNYLow, now: now)
checkEqual(dsSnap3c.windows.first?.tone(now: now), .healthy, "deepseek ¥4.99 stays healthy (no warning)")

let dsEmpty = """
{"is_available":false,"balance_infos":[{"currency":"USD","total_balance":"0.00","granted_balance":"0.00","topped_up_balance":"0.00"}]}
""".data(using: .utf8)!
let dsSnap4 = DeepSeekProvider.parse(data: dsEmpty, now: now)
checkEqual(dsSnap4.windows.first?.tone(now: now), .critical, "deepseek unavailable -> critical")

let dsMalformed = """
{"is_available":true,"balance_infos":[{"currency":"USD","total_balance":"not-a-number"}]}
""".data(using: .utf8)!
let dsSnap5 = DeepSeekProvider.parse(data: dsMalformed, now: now)
if case .error = dsSnap5.availability {
    check(true, "deepseek rejects non-numeric balance")
} else {
    check(false, "deepseek rejects non-numeric balance")
}

let dsMissingAvail = """
{"balance_infos":[{"currency":"USD","total_balance":"10.00"}]}
""".data(using: .utf8)!
let dsSnap6 = DeepSeekProvider.parse(data: dsMissingAvail, now: now)
if case .error = dsSnap6.availability {
    check(true, "deepseek requires is_available field")
} else {
    check(false, "deepseek requires is_available field")
}

let hugeFormatted = DeepSeekProvider.formatBalance(amount: 1e18, currency: "USD")
check(hugeFormatted.hasPrefix("$"), "huge balance formats without trapping (\(hugeFormatted))")

let workSnap = DeepSeekProvider.parse(data: dsUSD, now: now, profile: .work)
check(workSnap.id != dsSnap1.id && workSnap.windows.first?.id != dsSnap1.windows.first?.id, "distinct DeepSeek rows")
checkEqual(workSnap.windows.first?.label, "DeepSeek Work", "work label")
checkEqual(workSnap.windows.first?.displayValue, "$14.80", "work balance")
check(workSnap.windows.first?.detailTooltip?.contains("DeepSeek Work") == true, "work tooltip")

// 7b. DeepSeek Keychain key resolution caching & denial backoff
DeepSeekProvider.resetKeychainDenial()
var keychainCalls = 0
checkEqual(DeepSeekProvider.resolveAPIKey(reader: {
    keychainCalls += 1
    return .key("sk-test-cached")
}), .key("sk-test-cached"), "deepseek resolves key from keychain reader")
checkEqual(DeepSeekProvider.resolveAPIKey(profile: .work) { .keychainDenied }, .keychainDenied, "work does not reuse personal cache")
checkEqual(DeepSeekProvider.resolveAPIKey(reader: {
    keychainCalls += 1
    return .key("sk-should-not-call")
}), .key("sk-test-cached"), "deepseek caches keychain secret in memory")
checkEqual(keychainCalls, 1, "keychain reader called once when cached")

DeepSeekProvider.resetKeychainDenial()
keychainCalls = 0
checkEqual(DeepSeekProvider.resolveAPIKey(reader: {
    keychainCalls += 1
    return .keychainDenied
}), .keychainDenied, "deepseek reports keychain denied")
checkEqual(DeepSeekProvider.resolveAPIKey(profile: .work) { .key("work-test") }, .key("work-test"), "personal denial does not block work after reset")
checkEqual(DeepSeekProvider.resolveAPIKey(reader: {
    keychainCalls += 1
    return .key("sk-should-not-prompt-again")
}), .keychainDenied, "deepseek does not re-prompt keychain after denial until manual reset")
checkEqual(keychainCalls, 1, "denied keychain reader not spammed")
DeepSeekProvider.resetKeychainDenial()

// 8. Token file permission validation + child env filtering
let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("lmonitor-sec-\(UUID().uuidString)")
try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
let goodEnv = tmpDir.appendingPathComponent("good.env")
let badPermEnv = tmpDir.appendingPathComponent("badperm.env")
let symEnv = tmpDir.appendingPathComponent("sym.env")
FileManager.default.createFile(atPath: goodEnv.path, contents: Data("export DEEPSEEK_API_KEY=\"sk-ok\"\n".utf8), attributes: [.posixPermissions: 0o600])
FileManager.default.createFile(atPath: badPermEnv.path, contents: Data("DEEPSEEK_API_KEY=sk-bad\n".utf8), attributes: [.posixPermissions: 0o644])
try? FileManager.default.createSymbolicLink(atPath: symEnv.path, withDestinationPath: goodEnv.path)

checkEqual(ConfigPaths.readTokensEnvValidated(path: goodEnv.path), .loaded(["DEEPSEEK_API_KEY": "sk-ok"]), "0600 regular tokens.env accepted")
checkEqual(ConfigPaths.readTokensEnvValidated(path: badPermEnv.path), .insecurePermissions, "0644 tokens.env rejected")
checkEqual(ConfigPaths.readTokensEnvValidated(path: symEnv.path), .insecurePermissions, "symlink tokens.env rejected")
try? FileManager.default.removeItem(at: tmpDir)

setenv("DEEPSEEK_API_KEY", "sk-secret-do-not-leak", 1)
let childEnv = BinaryLocator.sanitizedChildEnvironment()
unsetenv("DEEPSEEK_API_KEY")
check(childEnv["DEEPSEEK_API_KEY"] == nil, "sanitized child env strips DEEPSEEK_API_KEY")

// 9. SubprocessRunner real timeout + grandchild FD non-deadlock test
let sem = DispatchSemaphore(value: 0)
Task {
    let t0 = Date()
    let timeoutRes = await SubprocessRunner.run(executable: "/bin/sh", arguments: ["-c", "sleep 5"], timeout: 0.3)
    let elapsed = Date().timeIntervalSince(t0)
    check(timeoutRes.timedOut, "subprocess timeout triggered")
    check(elapsed < 2.0, "subprocess timeout did not hang (\(elapsed)s)")

    let t1 = Date()
    let grandchildRes = await SubprocessRunner.run(executable: "/bin/sh", arguments: ["-c", "sleep 3 & echo ok"], timeout: 2.0)
    let elapsed1 = Date().timeIntervalSince(t1)
    let outStr = String(data: grandchildRes.stdout, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    checkEqual(outStr, "ok", "grandchild stdout captured")
    check(elapsed1 < 1.5, "grandchild inherited stdout FD did not deadlock (\(elapsed1)s)")
    sem.signal()
}
sem.wait()

if failures.isEmpty {
    print("LMonitorSelfTest: ALL \(passedCount) CHECKS PASSED")
    exit(0)
} else {
    for f in failures { fputs("\(f)\n", stderr) }
    fputs("LMonitorSelfTest: \(failures.count) FAILED, \(passedCount) passed\n", stderr)
    exit(1)
}
