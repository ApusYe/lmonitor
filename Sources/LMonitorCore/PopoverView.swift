import SwiftUI
import AppKit

struct PopoverView: View {
    @ObservedObject var store: MonitorStore
    var frozenNow: Date? = nil

    var body: some View {
        if let frozenNow {
            content(now: frozenNow)
        } else if store.isPopoverOpen {
            TimelineView(.periodic(from: .now, by: 10)) { context in
                content(now: context.date)
            }
        } else {
            content(now: Date())
        }
    }

    private func content(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            limitsSection(now: now)
                .padding(.vertical, 10)
        }
        .frame(width: UIMetrics.popoverWidth)
        .background {
            Button("") {
                store.manualRefresh()
            }
            .keyboardShortcut("r", modifiers: .command)
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
    }

    // MARK: - Limits Section (Auto-Hidden Uninstalled Providers)

    private func limitsSection(now: Date) -> some View {
        let providers = store.visibleProviders
        return VStack(alignment: .leading, spacing: 0) {
            if providers.isEmpty {
                EmptyProvidersView()
            } else {
                ForEach(Array(providers.enumerated()), id: \.element.id) { index, provider in
                    if index > 0 {
                        GroupSeparator()
                    }
                    providerRows(provider, now: now)
                }
            }
        }
    }

    @ViewBuilder
    private func providerRows(_ provider: AIProviderSnapshot, now: Date) -> some View {
        switch provider.availability {
        case .hidden:
            EmptyView()
        case .loading:
            QuotaFallbackRow(icon: provider.icon, label: provider.title, meta: nil, value: L10n.loading, tone: .unknown)
        case .empty(let msg):
            QuotaFallbackRow(icon: provider.icon, label: provider.title, meta: nil, value: msg, tone: .unknown)
        case .error(let msg):
            QuotaFallbackRow(icon: provider.icon, label: provider.title, meta: msg, value: L10n.noData, tone: .unknown, isWarningMeta: true)
        case .ready:
            ForEach(provider.windows) { window in
                QuotaWindowRow(
                    window: window,
                    now: now,
                    isHovered: store.hoveredID == window.id,
                    onHover: { store.setHover(id: window.id, hovering: $0) }
                )
            }
        }
    }
}

// MARK: - Empty Setup State

private struct EmptyProvidersView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.noProvidersTitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
            Text(L10n.noProvidersHint)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, UIMetrics.insetX)
        .padding(.vertical, 6)
    }
}

// MARK: - Quota & Balance Rows

struct QuotaWindowRow: View {
    let window: QuotaWindow
    let now: Date
    let isHovered: Bool
    let onHover: (Bool) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let resetPassed = window.isResetPassed(now: now)
        let stale = window.isStale(now: now)
        let tone = window.tone(now: now)
        let summary = Self.timerText(for: window, now: now)
        let value = Self.valueText(for: window, now: now)

        let rowContent = HStack(alignment: .center, spacing: UIMetrics.iconGap) {
            BrandIconView(kind: window.icon)

            VStack(alignment: .leading, spacing: 1) {
                Text(window.label)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let summary {
                    Text(summary)
                        .font(.system(size: 10.5, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: UIMetrics.valueGap)

            Text(value)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(valueColor(tone: tone))
                .frame(minWidth: 36, alignment: .trailing)
                .lineLimit(1)

            if window.isBalanceMode {
                StatusDot(
                    color: SemanticColors.forMetric(tone),
                    hollow: false,
                    dashed: (tone == .unknown || stale)
                )
            } else {
                ProgressRing(
                    fraction: (resetPassed || stale) ? nil : window.remainingPercent.map { $0 / 100.0 },
                    tone: tone
                )
            }
        }
        .frame(height: summary == nil ? 28 : 36)
        .contentShape(Rectangle())

        if let url = window.actionURL {
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                rowContent
                    .padding(.horizontal, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(
                                isHovered
                                    ? (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                                    : Color.clear
                            )
                    )
                    .padding(.horizontal, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover(perform: onHover)
            .help(Self.tooltipText(for: window, now: now))
            .accessibilityElement(children: .combine)
        } else {
            rowContent
                .padding(.horizontal, UIMetrics.insetX)
                .contentShape(Rectangle())
                .help(Self.tooltipText(for: window, now: now))
                .accessibilityElement(children: .combine)
        }
    }

    private func valueColor(tone: MetricTone) -> Color {
        if window.isBalanceMode || window.explicitTone != nil {
            switch tone {
            case .critical: return SemanticColors.critical
            case .warning: return SemanticColors.warning
            case .unknown: return Color(nsColor: .secondaryLabelColor)
            default: return Color.primary
            }
        }
        return (tone == .unknown || tone == .standby) ? Color(nsColor: .secondaryLabelColor) : Color.primary
    }

    static func timerText(
        for window: QuotaWindow,
        now: Date,
        calendar: Calendar? = nil,
        language: L10n.Language = L10n.current
    ) -> String? {
        if window.isBalanceMode || window.isResetPassed(now: now) || window.isStale(now: now) { return nil }
        return TimeFormatting.resetSummary(window.resetsAt, now: now, calendar: calendar, language: language)
    }

    static func valueText(for window: QuotaWindow, now: Date) -> String {
        let resetPassed = window.isResetPassed(now: now)
        let stale = window.isStale(now: now)
        if let display = window.displayValue {
            if stale {
                if let age = TimeFormatting.age(window.measuredAt, now: now) {
                    return L10n.snapshotAge(age)
                }
                return L10n.noData
            }
            return display
        }
        if resetPassed { return L10n.readyLabel }
        if stale {
            if let age = TimeFormatting.age(window.measuredAt, now: now) {
                return L10n.snapshotAge(age)
            }
            return L10n.noData
        }
        guard let pct = window.remainingPercent else { return L10n.noData }
        if window.percentFractionDigits > 0 {
            return String(format: "%.\(window.percentFractionDigits)f%%", locale: Locale(identifier: "en_US_POSIX"), pct)
        }
        return "\(Int(pct.rounded()))%"
    }

    static func tooltipText(
        for window: QuotaWindow,
        now: Date,
        calendar: Calendar? = nil,
        language: L10n.Language = L10n.current
    ) -> String {
        let resetPassed = window.isResetPassed(now: now)
        let stale = window.isStale(now: now)
        let detail = window.detailTooltip ?? ""
        if window.isBalanceMode, !detail.isEmpty { return detail }
        if !window.isBalanceMode, resetPassed {
            return detail.isEmpty ? L10n.standbyTooltip : "\(detail)\n\(L10n.standbyTooltip)"
        }
        if stale {
            guard let age = TimeFormatting.age(window.measuredAt, now: now) else { return detail }
            let snapshot = L10n.snapshotTooltip(age)
            return detail.isEmpty ? snapshot : "\(detail)\n\(snapshot)"
        }
        guard !window.isBalanceMode,
              let reset = TimeFormatting.resetTooltip(window.resetsAt, now: now, calendar: calendar, language: language) else { return detail }
        return detail.isEmpty ? reset : "\(detail)\n\(reset)"
    }
}

private struct QuotaFallbackRow: View {
    let icon: BrandIconKind
    let label: String
    let meta: String?
    let value: String
    let tone: MetricTone
    var isWarningMeta: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: UIMetrics.iconGap) {
            BrandIconView(kind: icon)

            Text(label)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: UIMetrics.valueGap)

            Text(meta ?? value)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isWarningMeta ? SemanticColors.warning : Color(nsColor: .secondaryLabelColor))
                .lineLimit(1)

            ProgressRing(fraction: nil, tone: tone)
        }
        .frame(height: 28)
        .padding(.horizontal, UIMetrics.insetX)
        .help(meta ?? value)
        .accessibilityElement(children: .combine)
    }
}
