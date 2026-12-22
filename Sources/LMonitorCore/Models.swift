import Foundation
import AppKit

enum VPNState: Equatable, Sendable {
    case on(Set<String>)
    case off
    case switching
    case unknown

    var isOn: Bool {
        if case .on = self { return true }
        return false
    }

    var title: String {
        switch self {
        case .on: return L10n.vpnOn
        case .off: return L10n.vpnOff
        case .switching: return L10n.vpnSwitching
        case .unknown: return L10n.vpnUnknown
        }
    }
}

struct Country: Equatable, Hashable, Sendable {
    let code: String

    init?(rawCode: String) {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count == 2, trimmed.unicodeScalars.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) else {
            return nil
        }
        self.code = trimmed
    }

    private static let renderabilityLock = NSLock()
    private static var renderabilityCache: [String: Bool] = [:]

    /// Detects whether Apple Color Emoji actually renders a color flag glyph for this code
    /// (e.g., CN-region macOS replaces certain flags with a monochrome crossed box).
    var hasRenderableFlag: Bool {
        Self.renderabilityLock.lock()
        if let cached = Self.renderabilityCache[code] {
            Self.renderabilityLock.unlock()
            return cached
        }
        Self.renderabilityLock.unlock()

        let rendered = Self.probeFlagHasColor(flag)
        Self.renderabilityLock.lock()
        Self.renderabilityCache[code] = rendered
        Self.renderabilityLock.unlock()
        return rendered
    }

    var renderableFlag: String? {
        hasRenderableFlag ? flag : nil
    }

    var menuBarSymbol: String {
        renderableFlag ?? code
    }

    private static func probeFlagHasColor(_ text: String) -> Bool {
        let side = 24
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: side,
            pixelsHigh: side,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return true
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 16)]).draw(at: .zero)
        NSGraphicsContext.restoreGraphicsState()

        for y in 0..<side {
            for x in 0..<side {
                guard let c = rep.colorAt(x: x, y: y), c.alphaComponent > 0.1 else { continue }
                let maxC = max(c.redComponent, c.greenComponent, c.blueComponent)
                let minC = min(c.redComponent, c.greenComponent, c.blueComponent)
                if maxC - minC > 0.08 {
                    return true
                }
            }
        }
        return false
    }

    var flag: String {
        let base: UInt32 = 127397
        var scalars = String.UnicodeScalarView()
        for scalar in code.unicodeScalars {
            if let regional = UnicodeScalar(base + scalar.value) {
                scalars.append(regional)
            }
        }
        return String(scalars)
    }

    var localizedName: String {
        let language = L10n.current
        let localeID: String
        switch language {
        case .zh: localeID = "zh_Hans_CN"
        case .ru: localeID = "ru_RU"
        case .en: localeID = "en_US"
        }
        let locale = Locale(identifier: localeID)
        if let name = locale.localizedString(forRegionCode: code), !name.isEmpty {
            if language == .ru && name == "Соединенные Штаты" { return "США" }
            if language == .en && name == "United States" { return "US" }
            return name.replacingOccurrences(of: "ё", with: "е").replacingOccurrences(of: "Ё", with: "Е")
        }
        return code
    }

    static func fromTrace(_ text: String) -> Country? {
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("loc=") {
                return Country(rawCode: String(line.dropFirst(4)))
            }
        }
        return nil
    }
}

enum EgressProbeState: Equatable, Sendable {
    case idle
    case checking
    case resolved(Country)
    case rateLimited(retryAfter: Date)
    case unavailable(String)

    var country: Country? {
        if case .resolved(let c) = self { return c }
        return nil
    }
}

struct EgressSnapshot: Equatable, Sendable {
    var chatGPT: EgressProbeState = .idle
    var claude: EgressProbeState = .idle
    var lastKnownFlags: String = ""
    var measuredAt: Date? = nil
    var routeEpoch: Int = 0
    var staleAfter: TimeInterval = 900

    var currentFlags: String {
        let c1 = chatGPT.country
        let c2 = claude.country
        let list: [Country?] = (c1 == c2) ? [c1] : [c1, c2]
        return list.compactMap { $0?.menuBarSymbol }.joined(separator: " ")
    }

    var isChecking: Bool {
        chatGPT == .checking || claude == .checking
    }

    func isStale(now: Date) -> Bool {
        guard let measuredAt else { return false }
        return now.timeIntervalSince(measuredAt) > staleAfter
    }
}

enum MetricTone: Equatable, Sendable {
    case healthy
    case warning
    case critical
    case standby
    case unknown
}

struct QuotaWindow: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let icon: BrandIconKind
    let remainingPercent: Double?
    let resetsAt: Date?
    let measuredAt: Date?
    let staleAfter: TimeInterval
    let isStandby: Bool
    /// Number of decimal places to display for percentage values (0 = integer, e.g. "86%"; 2 = "86.42%").
    let percentFractionDigits: Int
    /// Optional non-percentage display value (e.g. "$12.40" for prepaid API balance providers like DeepSeek).
    let displayValue: String?
    /// Explicit tone override when `displayValue` is used instead of percentage.
    let explicitTone: MetricTone?
    /// Optional detail tooltip (e.g. granted vs topped-up balance breakdown).
    let detailTooltip: String?
    /// Optional URL opened when clicking a balance row.
    let actionURL: URL?

    init(
        id: String,
        label: String,
        icon: BrandIconKind,
        remainingPercent: Double?,
        resetsAt: Date?,
        measuredAt: Date?,
        staleAfter: TimeInterval = 1800,
        isStandby: Bool = false,
        percentFractionDigits: Int = 0,
        displayValue: String? = nil,
        explicitTone: MetricTone? = nil,
        detailTooltip: String? = nil,
        actionURL: URL? = nil
    ) {
        self.id = id
        self.label = label
        self.icon = icon
        self.remainingPercent = remainingPercent
        self.resetsAt = resetsAt
        self.measuredAt = measuredAt
        self.staleAfter = staleAfter
        self.isStandby = isStandby
        self.percentFractionDigits = max(0, percentFractionDigits)
        self.displayValue = displayValue
        self.explicitTone = explicitTone
        self.detailTooltip = detailTooltip
        self.actionURL = actionURL
    }

    var isBalanceMode: Bool {
        displayValue != nil
    }

    func isResetPassed(now: Date) -> Bool {
        if isStandby { return true }
        guard let resetsAt else { return false }
        return resetsAt <= now
    }

    func isStale(now: Date) -> Bool {
        guard let measuredAt else { return true }
        return now.timeIntervalSince(measuredAt) > staleAfter
    }

    func tone(now: Date) -> MetricTone {
        if let explicitTone {
            if isStale(now: now) { return .unknown }
            return explicitTone
        }
        guard let pct = remainingPercent else { return .unknown }
        if isResetPassed(now: now) { return .standby }
        if isStale(now: now) { return .unknown }
        if pct <= 10 { return .critical }
        if pct <= 30 { return .warning }
        return .healthy
    }
}

enum ProviderAvailability: Equatable, Sendable {
    case hidden
    case loading
    case ready
    case empty(String)
    case error(String)
}

struct AIProviderSnapshot: Equatable, Sendable {
    let id: String
    let title: String
    let icon: BrandIconKind
    var availability: ProviderAvailability = .hidden
    var windows: [QuotaWindow] = []
    var measuredAt: Date? = nil
    var staleAfter: TimeInterval = 1800

    var isVisible: Bool {
        availability != .hidden
    }

    func isStale(now: Date) -> Bool {
        guard let measuredAt else { return false }
        return now.timeIntervalSince(measuredAt) > staleAfter
    }
}
