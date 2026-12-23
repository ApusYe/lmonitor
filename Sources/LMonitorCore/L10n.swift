import Foundation

enum L10n {
    enum Language: Equatable, Sendable { case zh, en, ru }

    static func language(override: String?, preferredLanguages: [String]) -> Language {
        let explicit = override?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let tag = (explicit.isEmpty ? preferredLanguages.first ?? "" : explicit).lowercased()
        if tag.hasPrefix("zh") { return .zh }
        if tag.hasPrefix("ru") { return .ru }
        return .en
    }

    static var current: Language {
        language(override: ProcessInfo.processInfo.environment["LMONITOR_LANG"], preferredLanguages: Locale.preferredLanguages)
    }

    static var isRussian: Bool { current == .ru }
    static var isChinese: Bool { current == .zh }

    static func t(zh: String, en: String, ru: String, language: Language = current) -> String {
        switch language {
        case .zh: return zh
        case .en: return en
        case .ru: return ru
        }
    }

    static var vpnOn: String { t(zh: "VPN 已连接", en: "VPN connected", ru: "VPN подключен") }
    static var vpnOff: String { t(zh: "VPN 已关闭", en: "VPN off", ru: "VPN выключен") }
    static var vpnSwitching: String { t(zh: "切换中", en: "Switching", ru: "Переключение") }
    static var vpnUnknown: String { t(zh: "状态未知", en: "Status unknown", ru: "Статус неизвестен") }

    static var splitRoutes: String { t(zh: "分流路由", en: "Split routes", ru: "Разные маршруты") }
    static var checkingRoute: String { t(zh: "检测路由中", en: "Checking route", ru: "Проверка маршрута") }
    static var egressDisabled: String { t(zh: "国家检测已关闭", en: "Country check off", ru: "Проверка страны выкл") }
    static var rateLimitedRetry: String { t(zh: "请求受限，稍后重试", en: "Rate limited, retrying soon", ru: "Лимит проверок, повтор скоро") }
    static var noData: String { t(zh: "无数据", en: "no data", ru: "нет данных") }
    static var loading: String { t(zh: "加载中", en: "loading", ru: "загрузка") }
    static var resetLabel: String { t(zh: "已重置", en: "reset", ru: "сброс") }
    static var readyLabel: String { t(zh: "就绪", en: "ready", ru: "готово") }

    static func resetToday(_ time: String, language: Language = current) -> String {
        t(zh: "今天 \(time)", en: "Today \(time)", ru: "Сегодня \(time)", language: language)
    }

    static func resetTomorrow(_ time: String, language: Language = current) -> String {
        t(zh: "明天 \(time)", en: "Tomorrow \(time)", ru: "Завтра \(time)", language: language)
    }

    static func resetFullTooltip(_ formatted: String, language: Language = current) -> String {
        t(zh: "重置时间：\(formatted)", en: "Resets at: \(formatted)", ru: "Сброс: \(formatted)", language: language)
    }

    static var noResponse: String { t(zh: "无响应", en: "No response", ru: "Нет ответа") }
    static var routeIntercepted: String { t(zh: "路由被拦截", en: "Route intercepted", ru: "Перехват маршрута") }
    static var unknownResponse: String { t(zh: "未知响应", en: "Unknown response", ru: "Неизвестный ответ") }
    static var timeout: String { t(zh: "超时", en: "Timeout", ru: "Таймаут") }
    static var noNetwork: String { t(zh: "无网络", en: "No network", ru: "Нет сети") }
    static func httpCode(_ code: Int) -> String { t(zh: "HTTP \(code)", en: "HTTP \(code)", ru: "Код \(code)") }

    static func providerTimeout(_ name: String) -> String { t(zh: "\(name) 响应超时", en: "\(name) timed out", ru: "\(name) не отвечает") }
    static func providerError(_ name: String) -> String { t(zh: "\(name) 错误", en: "\(name) error", ru: "Ошибка \(name)") }
    static var signInRequired: String { t(zh: "需要登录", en: "Sign in required", ru: "Нужен вход") }
    static var usageBlocked: String { t(zh: "额度已受限", en: "Usage blocked", ru: "Лимит заблокирован") }
    static var claudeSetupHint: String { t(zh: "请配置 statusLine", en: "configure statusLine", ru: "настройте statusLine") }
    static func snapshotAge(_ age: String) -> String { t(zh: "缓存 \(age)", en: "cached \(age)", ru: "снимок \(age)") }
    static func snapshotTooltip(_ age: String) -> String { t(zh: "\(age) 前的快照", en: "Snapshot from \(age) ago", ru: "Снимок от \(age) назад") }
    static var standbyTooltip: String {
        t(zh: "窗口已重置 · 下次请求或按 ⌘R 更新", en: "Window reset · updates on first request or ⌘R",
          ru: "Окно сбросилось · обновится при первом запросе или ⌘R")
    }

    static var balanceUnavailable: String { t(zh: "余额已耗尽", en: "Unavailable", ru: "Баланс исчерпан") }
    static var invalidKey: String { t(zh: "密钥无效", en: "Invalid key", ru: "Неверный ключ") }
    static var insecureTokenFile: String { t(zh: "请设置 chmod 600", en: "Fix chmod 600", ru: "Нужен chmod 600") }
    static var keychainDenied: String { t(zh: "钥匙串未授权", en: "Keychain denied", ru: "Нет доступа к связке") }

    static var deepSeekPersonal: String { t(zh: "DeepSeek 个人", en: "DeepSeek Personal", ru: "DeepSeek Личный") }

    static func deepSeekBalanceTitle(_ formatted: String, title: String) -> String {
        t(zh: "\(title) API 余额：\(formatted)", en: "\(title) API balance: \(formatted)", ru: "Баланс \(title) API: \(formatted)")
    }

    static func deepSeekBalanceBreakdown(toppedUp: String, granted: String) -> String {
        t(zh: "充值 \(toppedUp) · 赠送 \(granted)", en: "Topped up \(toppedUp) · granted \(granted)", ru: "Пополнено \(toppedUp) · бонус \(granted)")
    }

    static var noProvidersTitle: String { t(zh: "未检测到服务", en: "No providers detected", ru: "Провайдеры не найдены") }
    static var noProvidersHint: String {
        t(zh: "请安装 claude、codex、agy 或配置 DEEPSEEK_API_KEY", en: "Install claude, codex, agy or add DEEPSEEK_API_KEY",
          ru: "Установите claude, codex, agy или добавьте DEEPSEEK_API_KEY")
    }

    static var menuRefresh: String { t(zh: "刷新", en: "Refresh", ru: "Обновить") }
    static var menuOpenOnHover: String { t(zh: "悬停时打开", en: "Open on hover", ru: "Открывать при наведении") }
    static var menuCheckEgress: String { t(zh: "检测出口国家", en: "Check egress country", ru: "Проверять страну выхода") }
    static var menuOpenConfig: String { t(zh: "打开配置 (tokens.env)", en: "Open config (tokens.env)", ru: "Открыть конфиг (tokens.env)") }
    static var menuClaudeUsage: String { t(zh: "Claude 用量", en: "Claude Usage", ru: "Лимиты Claude") }
    static var menuCodexUsage: String { t(zh: "ChatGPT Codex 用量", en: "ChatGPT Codex", ru: "ChatGPT Codex") }
    static var menuDeepSeekUsage: String { t(zh: "DeepSeek 用量", en: "DeepSeek Usage", ru: "Баланс DeepSeek") }
    static var menuQuit: String { t(zh: "退出", en: "Quit", ru: "Выход") }

    static var alertSuffix: String { t(zh: "需要关注", en: "alert", ru: "требуется внимание") }
    static var warningSuffix: String { t(zh: "余量偏低", en: "low remaining", ru: "низкий остаток") }
}
