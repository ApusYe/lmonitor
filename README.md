# lmonitor

Native macOS menu bar monitor for **AI coding limits & API balance**.

Built in pure SwiftUI + AppKit (zero Electron, zero external dependencies, pure vector icons).

<p align="center">
  <img src="docs/preview-dark.png" width="340" alt="lmonitor dark mode" />
  <img src="docs/preview-light.png" width="340" alt="lmonitor light mode" />
</p>

## What it monitors

| Provider | What is shown | How it works |
|---|---|---|
| **Antigravity** | `Gemini 5h`, `Gemini 7d`, `Claude & GPT` remaining % + countdown & natural absolute reset time (`今天 16:42`, `明天 09:00`, `12-26 18:30`) | Local `agy usage --json` |
| **OpenAI Codex** | `Codex 5h` / `Codex 7d` remaining % + countdown & natural absolute reset time | Local `codex app-server` JSON-RPC (`account/rateLimits/read`) |
| **DeepSeek API** | Account balance (`$USD` / `¥CNY`) + status dot (click opens usage console) | Official `GET https://api.deepseek.com/user/balance` (API key read from macOS Keychain) |

- Hover any quota row to view the full reset timestamp with year and local timezone (e.g. `重置时间：2026-12-26 18:30 (GMT+8)`).
- Providers you do not have installed or configured are **hidden automatically**.
- UI language follows macOS locale (**Simplified Chinese**, **English**, **Russian**) and supports `LMONITOR_LANG` (`zh` / `en` / `ru`) override.
- Menu bar uses a minimalist monochrome template ring icon with no alert/warning dot.

## Requirements

- **Runtime:** macOS 14 (Sonoma) or newer
- **Build from source:** Swift 5.9+ via Apple Command Line Tools (`xcode-select --install`)

## Install

Build locally from source (no Gatekeeper quarantine warning on Apple Silicon or Intel), install `~/Applications/lmonitor.app`, and set up auto-start on login:

```bash
./scripts/install.sh --local --test
```

## DeepSeek API balance (macOS Keychain)

`lmonitor` displays separate balances for these generic password items in the macOS login Keychain. Missing accounts are hidden. Each account has its own key cache, authorization state and rate-limit timer.

| Profile | Service | Account |
| --- | --- | --- |
| Personal | `AskAIChat` | `api-key-deepseek` |
| Work | `com.lh.contract-review-webui.llm.api-key` | `api.deepseek.com` |

Match both **Service** and **Account** exactly. `lmonitor` does not use `tokens.env` or environment variables for DeepSeek. Keys are cached only in memory and never forwarded to child CLIs.

After installation or a rebuild, macOS may ask for permission separately for each item. Choose **Always Allow** for each account you want to monitor. If you dismissed a prompt or replaced a key, open the popover and press `⌘R` to reload both keys. This does not bypass rate limits.

## Controls & Polling

- **Left-click** menu bar icon: open popover (optional hover mode in right-click menu).
- **`⌘R`** (or right-click -> **Refresh**): force immediate refresh.
- **Popover open:** countdowns and relative timestamps refresh every 10 seconds (paused when closed).
- **Background refresh:** every 5 minutes for AI quotas/balances, and 3 seconds after macOS wake.

## Privacy & Security

- **No backend, no analytics, no telemetry.**
- **Zero AI tokens consumed** (never triggers inference to check quotas).
- **Sanitized child environments:** local CLIs (`agy`, `codex`) run with a minimal allowlisted environment and never receive API keys.
- **Exact outbound network traffic:**
  1. `https://api.deepseek.com/user/balance` (only when the Keychain item exists).
  2. Local CLI calls (`agy`, `codex`) use their own authentication.

## Uninstall

```bash
./scripts/uninstall.sh
```

Pass `--purge` to also remove `~/.config/lmonitor` and `~/.cache/lmonitor`.

## License

MIT
