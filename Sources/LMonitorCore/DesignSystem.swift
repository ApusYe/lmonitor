import SwiftUI
import AppKit

enum UIMetrics {
    static let popoverWidth: CGFloat = 312
    static let insetX: CGFloat = 16
    static let iconBox: CGFloat = 16
    static let iconGap: CGFloat = 8
    static let textRailX: CGFloat = 40 // 16 + 16 + 8
    static let indicatorBox: CGFloat = 16
    static let valueGap: CGFloat = 8
    static let ringSize: CGFloat = 14
    static let ringStroke: CGFloat = 2
    static let dotSize: CGFloat = 8
}

enum SemanticColors {
    static let healthyNSColor = NSColor(srgbRed: 0.24, green: 0.61, blue: 0.27, alpha: 1.0)
    static let healthy = Color(nsColor: healthyNSColor)
    static let warning = Color(nsColor: .systemOrange)
    static let critical = Color(nsColor: .systemRed)

    static func forMetric(_ tone: MetricTone) -> Color {
        switch tone {
        case .healthy, .standby: return healthy
        case .warning: return warning
        case .critical: return critical
        case .unknown: return Color(nsColor: .tertiaryLabelColor)
        }
    }
}

struct HairlineDivider: View {
    var leadingInset: CGFloat = UIMetrics.insetX
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
            .frame(height: 0.5)
            .padding(.leading, leadingInset)
            .padding(.trailing, UIMetrics.insetX)
    }
}

struct GroupSeparator: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.08))
            .frame(height: 0.5)
            .padding(.leading, UIMetrics.textRailX)
            .padding(.trailing, UIMetrics.insetX)
            .padding(.vertical, 6)
    }
}

struct IndicatorSlot<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(width: UIMetrics.indicatorBox, height: UIMetrics.indicatorBox, alignment: .center)
    }
}

struct ProgressRing: View {
    let fraction: Double?
    let tone: MetricTone

    var body: some View {
        IndicatorSlot {
            ZStack {
                if tone == .standby {
                    Circle()
                        .stroke(SemanticColors.healthy.opacity(0.55), lineWidth: 1.6)
                    Image(systemName: "checkmark")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(SemanticColors.healthy)
                } else if tone == .unknown || fraction == nil {
                    Circle()
                        .stroke(
                            Color(nsColor: .tertiaryLabelColor),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 2.5])
                        )
                } else {
                    let clamped = max(0, min(1, fraction ?? 0))
                    Circle()
                        .stroke(Color.primary.opacity(0.12), lineWidth: UIMetrics.ringStroke)
                    Circle()
                        .trim(from: 0, to: clamped)
                        .stroke(
                            SemanticColors.forMetric(tone),
                            style: StrokeStyle(lineWidth: UIMetrics.ringStroke, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }
            }
            .frame(width: UIMetrics.ringSize, height: UIMetrics.ringSize)
        }
        .accessibilityHidden(true)
    }
}

struct StatusDot: View {
    let color: Color
    var hollow: Bool = false
    var dashed: Bool = false

    var body: some View {
        IndicatorSlot {
            Group {
                if dashed {
                    Circle()
                        .stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2]))
                } else if hollow {
                    Circle()
                        .stroke(color, lineWidth: 1.5)
                } else {
                    Circle()
                        .fill(color)
                }
            }
            .frame(width: UIMetrics.dotSize, height: UIMetrics.dotSize)
        }
        .accessibilityHidden(true)
    }
}

enum TimeFormatting {
    private static var defaultCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal
    }

    private static func format(_ date: Date, pattern: String, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    static func resetAbsolute(_ resetDate: Date?, now: Date, calendar: Calendar? = nil, language: L10n.Language = L10n.current) -> String? {
        guard let resetDate, resetDate > now else { return nil }
        let cal = calendar ?? defaultCalendar
        if cal.isDate(resetDate, inSameDayAs: now) {
            return L10n.resetToday(format(resetDate, pattern: "HH:mm", calendar: cal), language: language)
        }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)),
           cal.isDate(resetDate, inSameDayAs: tomorrow) {
            return L10n.resetTomorrow(format(resetDate, pattern: "HH:mm", calendar: cal), language: language)
        }
        return format(resetDate, pattern: "MM-dd HH:mm", calendar: cal)
    }

    static func resetSummary(_ resetDate: Date?, now: Date, calendar: Calendar? = nil, language: L10n.Language = L10n.current) -> String? {
        guard let absolute = resetAbsolute(resetDate, now: now, calendar: calendar, language: language),
              let countdown = resetCountdown(resetDate, now: now) else { return nil }
        return "\(countdown) · \(absolute)"
    }

    static func resetTooltip(_ resetDate: Date?, now: Date, calendar: Calendar? = nil, language: L10n.Language = L10n.current) -> String? {
        guard let resetDate, resetDate > now else { return nil }
        let cal = calendar ?? defaultCalendar
        let formatted = format(resetDate, pattern: "yyyy-MM-dd HH:mm (O)", calendar: cal)
        return L10n.resetFullTooltip(formatted, language: language)
    }

    static func age(_ date: Date?, now: Date) -> String? {
        guard let date else { return nil }
        let sec = Int(max(0, now.timeIntervalSince(date)))
        if sec < 60 { return "\(max(1, sec))s" }
        let min = sec / 60
        if min < 60 { return "\(min)m" }
        let hr = min / 60
        if hr < 24 { return "\(hr)h" }
        return "\(hr / 24)d"
    }

    static func resetCountdown(_ resetDate: Date?, now: Date) -> String? {
        guard let resetDate else { return nil }
        let interval = resetDate.timeIntervalSince(now)
        if interval <= 0 { return L10n.resetLabel }
        let mins = Int(interval) / 60
        if mins < 1 { return "<1m" }
        if mins < 60 { return "\(mins)m" }
        let hrs = mins / 60
        let remMins = mins % 60
        if hrs < 24 {
            return remMins > 0 ? "\(hrs)h \(remMins)m" : "\(hrs)h"
        }
        let days = hrs / 24
        let remHrs = hrs % 24
        return remHrs > 0 ? "\(days)d \(remHrs)h" : "\(days)d"
    }
}
