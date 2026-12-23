# Agent Setup & Customization Guide (lmonitor)

If a user asked you to install, configure, or customize `lmonitor` on their Mac, follow this guide.

## 1. Prerequisites Check

- macOS 14+ (`sw_vers`)
- Swift 5.9+ via Apple Command Line Tools (`swift --version`). If missing, tell the user to run `xcode-select --install`.
- Check which AI tools the user has installed:
  - `which codex agy` (also check `~/.local/bin`, `/opt/homebrew/bin`, `mise`, `asdf`, `nvm`, `fnm`, `volta`, `bun`).

## 2. Install & Verify

From this repository root:

```bash
./scripts/install.sh --local --test
```

What this does:
1. Runs `swift run LMonitorSelfTest` (all checks must pass).
2. Builds release binary (`swift build -c release --product lmonitor`).
3. Packages `~/Applications/lmonitor.app` (`LSUIElement=true`), ad-hoc signs it, and verifies with `codesign --verify --strict`.
4. Registers and starts LaunchAgent `~/Library/LaunchAgents/local.lmonitor.plist`.
5. Leaves any existing custom Claude `"statusLine"` in `~/.claude/settings.json` untouched.

Verify it is running:

```bash
launchctl print "gui/$(id -u)/local.lmonitor" | head -n 20
~/Applications/lmonitor.app/Contents/MacOS/lmonitor --version
```

## 3. Handling Edge Cases for the User

- **User has a non-standard binary path** (for `codex` or `agy`):
  Add that directory to `BinaryLocator.searchDirectories` in `Sources/LMonitorCore/Providers.swift` and re-run `./scripts/install.sh --local`.
- **DeepSeek API balance:**
  Personal and Work use separate macOS Keychain generic passwords. See the [Service and Account table](README.md#deepseek-api-balance-macos-keychain). Match both fields exactly; never fall back to another account, an environment variable or a file. Never read, echo, or log secrets during troubleshooting. Use `--render-demo` to check both rows with synthetic data. After a rebuild, macOS may prompt separately for each item. Press `⌘R` in the popover to retry after denial.

## 4. Customizing & Extending lmonitor

Every module is small, self-contained Swift under `Sources/LMonitorCore/`:

| File | Purpose |
|---|---|
| `Providers.swift` | Active providers (`AntigravityProvider`, `CodexProvider`, `DeepSeekProvider`) and `BinaryLocator` |
| `MonitorStore.swift` | Polling intervals (5m telemetry, 60s status bar tick) and state aggregation |
| `PopoverView.swift` | Popover layout, 10s open-popover refresh, rows, and full reset tooltips |
| `BrandIcons.swift` | Pure SwiftUI vector icons (15x15 Canvas) |
| `DesignSystem.swift` | Grid rails (`popoverWidth = 312`), `ProgressRing`, `StatusDot`, `TimeFormatting` (countdown + natural absolute reset time) |
| `AppDelegate.swift` | Monochrome template menu bar ring (`16x16`), hover mode, right-click menu |
| `L10n.swift` | ZH/EN/RU localization strings with `LMONITOR_LANG` override |

After any edit:
1. Run `swift run LMonitorSelfTest`
2. Visually inspect rendered popovers via:
   `~/Applications/lmonitor.app/Contents/MacOS/lmonitor --render-demo /tmp/lmonitor-preview`
3. Rebuild and reinstall with `./scripts/install.sh --local`.
