import Foundation
import Combine

@MainActor
final class MonitorStore: ObservableObject {
    @Published var antigravity: AIProviderSnapshot = AIProviderSnapshot(
        id: "antigravity",
        title: "Antigravity",
        icon: .antigravity,
        availability: AntigravityProvider.isInstalled ? .loading : .hidden
    )
    @Published var codex: AIProviderSnapshot = AIProviderSnapshot(
        id: "codex",
        title: "Codex",
        icon: .openai,
        availability: CodexProvider.isInstalled ? .loading : .hidden
    )
    @Published var deepseek = Dictionary(uniqueKeysWithValues: DeepSeekProvider.Profile.allCases.map {
        ($0, DeepSeekProvider.initialSnapshot($0))
    })
    @Published var isRefreshing: Bool = false
    @Published var lastRefreshAt: Date? = nil
    @Published var isPopoverOpen: Bool = false
    @Published var hoveredID: String? = nil
    @Published var openOnHover: Bool {
        didSet {
            UserDefaults.standard.set(openOnHover, forKey: Self.openOnHoverKey)
            onHoverSettingChanged?(openOnHover)
        }
    }

    var onStatusBarNeedsUpdate: (() -> Void)?
    var onHoverSettingChanged: ((Bool) -> Void)?

    private static let openOnHoverKey = "lmonitor.openOnHover"

    private var telemetryTaskToken: Int = 0
    private var pendingManualRefresh: Bool = false
    private var wakeTask: Task<Void, Never>?
    private var statusBarTickTask: Task<Void, Never>?
    private var periodicTelemetryTask: Task<Void, Never>?
    private var telemetryTask: Task<Void, Never>?
    private var lastTelemetryRefresh: Date = .distantPast

    init() {
        self.openOnHover = UserDefaults.standard.bool(forKey: Self.openOnHoverKey)
    }

    var visibleProviders: [AIProviderSnapshot] {
        let balances = DeepSeekProvider.Profile.allCases.compactMap { deepseek[$0] }
        return ([antigravity, codex] + balances).filter(\.isVisible)
    }

    func setHover(id: String, hovering: Bool) {
        if hovering {
            hoveredID = id
        } else if hoveredID == id {
            hoveredID = nil
        }
    }

    func start() {
        refreshTelemetry(force: true)

        // Keep menu bar alert/warning pip synchronized with time.
        statusBarTickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled, let self else { break }
                self.onStatusBarNeedsUpdate?()
            }
        }

        periodicTelemetryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard !Task.isCancelled, let self else { break }
                self.refreshTelemetry(force: false)
            }
        }
    }

    func stop() {
        wakeTask?.cancel()
        statusBarTickTask?.cancel()
        periodicTelemetryTask?.cancel()
        telemetryTask?.cancel()
    }

    func handleWake() {
        wakeTask?.cancel()
        wakeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self else { return }
            self.refreshTelemetry(force: true)
        }
    }

    func handlePopoverOpen() {
        isPopoverOpen = true
        if Date().timeIntervalSince(lastTelemetryRefresh) > 60 {
            refreshTelemetry(force: false)
        }
    }

    func handlePopoverClose() {
        isPopoverOpen = false
        hoveredID = nil
    }

    func manualRefresh() {
        DeepSeekProvider.resetKeychainDenial()
        refreshTelemetry(force: true)
    }

    func hasAlertCondition(now: Date = Date()) -> Bool {
        for provider in visibleProviders {
            if provider.windows.contains(where: { $0.tone(now: now) == .critical }) {
                return true
            }
        }
        return false
    }

    func hasWarningCondition(now: Date = Date()) -> Bool {
        for provider in visibleProviders {
            if provider.windows.contains(where: { $0.tone(now: now) == .warning }) {
                return true
            }
        }
        return false
    }

    private func refreshTelemetry(force: Bool) {
        if telemetryTask != nil {
            if force { pendingManualRefresh = true }
            return
        }
        if !force && Date().timeIntervalSince(lastTelemetryRefresh) < 45 { return }

        telemetryTaskToken += 1
        let token = telemetryTaskToken
        isRefreshing = true
        telemetryTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.telemetryTaskToken == token {
                    self.isRefreshing = false
                    self.telemetryTask = nil
                    self.lastTelemetryRefresh = Date()
                    self.lastRefreshAt = self.lastTelemetryRefresh
                    self.onStatusBarNeedsUpdate?()

                    if self.pendingManualRefresh {
                        self.pendingManualRefresh = false
                        self.refreshTelemetry(force: true)
                    }
                }
            }

            enum ProviderUpdate: Sendable {
                case antigravity(AIProviderSnapshot)
                case codex(AIProviderSnapshot)
                case deepseek(DeepSeekProvider.Profile, AIProviderSnapshot)
            }

            await withTaskGroup(of: ProviderUpdate.self) { group in
                group.addTask { .antigravity(await AntigravityProvider.fetch()) }
                group.addTask { .codex(await CodexProvider.fetch()) }
                for profile in DeepSeekProvider.Profile.allCases {
                    group.addTask { .deepseek(profile, await DeepSeekProvider.fetch(profile)) }
                }

                for await update in group {
                    guard !Task.isCancelled else { break }
                    switch update {
                    case .antigravity(let snap):
                        if !Self.shouldPreserve(existing: self.antigravity, incoming: snap, force: force) {
                            self.antigravity = snap
                        }
                    case .codex(let snap):
                        if !Self.shouldPreserve(existing: self.codex, incoming: snap, force: force) {
                            self.codex = snap
                        }
                    case .deepseek(let profile, let snap):
                        if let existing = self.deepseek[profile],
                           Self.shouldPreserve(existing: existing, incoming: snap, force: force) { continue }
                        self.deepseek[profile] = snap
                    }
                    self.onStatusBarNeedsUpdate?()
                }
            }
        }
    }

    private static func shouldPreserve(existing: AIProviderSnapshot, incoming: AIProviderSnapshot, force: Bool) -> Bool {
        guard case .error = incoming.availability,
              existing.availability == .ready,
              !existing.windows.isEmpty,
              let measured = existing.measuredAt else {
            return false
        }
        let age = Date().timeIntervalSince(measured)
        let maxAge: TimeInterval = force ? 600 : existing.staleAfter
        return age < maxAge
    }
}
