# MyPi iOS

Native iOS/iPadOS companion app for [MyPi](https://github.com/theojamesvibes/mypi) — a self-hosted Pi-hole aggregation dashboard.

## Features

- Dashboard with live stat cards (tap **Blocked** or **Unique Clients** to drill into per-domain / per-client detail), an interactive Query Activity chart with three modes — **All** (permitted vs blocked bars), **Blocked %** (trend line), and **By Device** (stacked per-Pi-hole, in each instance's server-assigned color) — with drag-to-scrub bucket details and readable sparse axes, a Query Types donut (iPhone and iPad), top domains/clients with proportional in-row bars, and a per-instance systems table
- Shared time-range picker on Dashboard and Query Log: **15m, 1h, Today, 24h, 48h, 7d, 30d** — mirrors the MyPi web dashboard, defaults to **Today**
- Query log with filtering (all / permitted / blocked / unique clients) and, on servers with more than one Pi-hole, a Device chip to filter by a specific instance (same as the web Query Log's dropdown); an in-app legend explains each status icon, and the search bar filters locally across domain, client IP, client name, status, record type, and instance name
- Tap any query for its full detail — exact time, record type, raw Pi-hole status, reply type and time, client name and IP, answering Pi-hole — with plain-English explanations, the domain's allow/deny-list status, and for blocked queries which adlist or deny entry blocked it. From there, drill down to every query for that domain or from that client (server-side, like the Domain / Client boxes on the web Query Log). The app stays read-only: allow/block actions remain on the web UI
- Multi-site support — manage multiple MyPi servers (e.g. home + office) with per-site connection indicators (green = reachable and authenticated, red = not). Switching sites is instant — Dashboard and Query Log view models are cached per site so the prior state is still on screen
- Always-visible "Updated X ago" label at the top of Dashboard and Query Log; a banner appears when the active site is unreachable, showing the retry cadence
- Swipe left/right (iPhone and iPad) to move between Dashboard / Query Log / Settings — interactive page slide with tap-to-switch on the bottom tab bar
- Secure Keychain storage for API keys and TLS certificate fingerprints
- Full TLS validation by default; opt-in self-signed support with TOFU cert pinning; Settings shows the negotiated TLS protocol version
- Connection Status and Server Version surfaced in Settings, with every observable state (Connecting / Connected / Unauthorized / Offline / TLS error / Error)
- Offline-resilient: cached data shown when connectivity is lost, stale banner after 2 missed syncs
- Background refresh via `BGAppRefreshTask`

## Requirements

- iOS 18+ / iPadOS 18+
- Xcode 26 or 27 (CI builds and tests with both; releases are archived with Xcode 27)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- A running [MyPi](https://github.com/theojamesvibes/mypi) server (v1.4.6+)

## Getting Started

```bash
brew install xcodegen
git clone https://github.com/theojamesvibes/mypi-ios.git
cd mypi-ios
xcodegen generate
open MyPi.xcodeproj
```

Then select your target device or simulator and press Run.

### Command-line build (optional)

Xcode's Run button handles signing automatically. If you prefer to build from the terminal for the simulator, use ad-hoc signing — a fully unsigned build fails at runtime because the Keychain rejects API-key writes without entitlements:

```bash
xcodebuild -project MyPi.xcodeproj -scheme MyPi -configuration Debug \
  -destination "platform=iOS Simulator,name=iPhone 17 Pro Max" \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=YES \
  build
```

On real devices a fully signed build (with a proper Apple Developer Team) uses the Keychain natively; the `UserDefaults` fallback in `KeychainStore` is compiled into simulator builds only (since 0.5.1) and does not exist in a device build.

## Configuration

On first launch the app presents a setup sheet. Enter:

- **Server URL** — e.g. `https://mypi.home.example.com` or `https://192.168.1.10:8080`
- **API Key** — generate one in MyPi → Settings → API Keys
- **Allow self-signed certificates** — enable if your server uses a self-signed or internal CA cert (prompts to trust and pin the cert on first connection)

Additional sites can be added via the Sites button in the navigation bar.

## Project Structure

```
MyPi/
  App/               — App entry point and global state
  Models/            — Data models (Site, API response types, cache)
  Networking/        — URLSession client, TLS delegate, network monitor
  Storage/           — Keychain, site store, disk cache
  ViewModels/        — Observable ViewModels (Dashboard, QueryLog)
  Views/
    Root/            — ContentView, top-level navigation
    Onboarding/      — First-launch setup and cert-trust sheets
    Dashboard/       — Stat cards, chart, systems table, top lists
    QueryLog/        — Query list, row, and filter views
    Sites/           — Site list and site form
    Settings/        — App settings view
    Common/          — Shared error and loading views
```

## Security

- **Secrets in the iOS Keychain only.** Per-site API keys and pinned TLS certificate fingerprints are stored with `kSecAttrAccessibleWhenUnlocked` and scoped to this bundle (no sharing groups). Never written to `sites.json`, never logged. On unsigned simulator builds a UserDefaults fallback is used because the simulator Keychain rejects writes without an entitlement; that fallback is compiled into simulator builds only, so a device build has no code path that writes a secret anywhere but the Keychain.
- **TLS defaults to full OS trust.** App Transport Security is strict (`NSAllowsArbitraryLoads = false`). Plain HTTP is rejected by iOS itself, not just by the app.
- **Self-signed servers are opt-in per site, with TOFU cert pinning.** When "Allow self-signed" is on, the app pins the first leaf certificate it sees (SHA-256 fingerprint stored in Keychain) and rejects every subsequent certificate whose fingerprint doesn't match. There's no UI bypass once a cert is pinned. Legitimate rotation is handled by the **Re-pin Certificate** button in Settings, which reruns the TOFU handshake explicitly. Self-signed mode only persists together with a pinned fingerprint — if the server's certificate actually validates against the OS trust store, the site is saved as a regular fully-validated HTTPS site — and unpinned connections outside the explicit trust prompt fail closed (since 0.3.2).
- **API key in the `X-API-Key` header only.** No cookies, no bearer tokens, no URL query-string auth.
- **The key stays with the server you configured.** Requests are HTTPS-only (checked in the app as well as by App Transport Security), and a redirect is followed only when it stays on the same host and port — a redirect to another origin is refused, because the header would travel with it (since 0.5.1).
- **Nothing is cached by the system networking layer.** The URL session is ephemeral with no URL cache, cookie store or credential store, so responses and request headers are never written to the system's `Cache.db`; the only copy on disk is the app's own cache, under complete file protection (since 0.5.1).
- **Site deletion is clean.** Removing a site wipes its Keychain entries (API key + pinned fingerprint) and every per-site disk-cache file via prefix match.
- **No third-party SDKs.** No analytics, no telemetry, no crash reporter, no advertising identifier access.

**External audit.** v0.1.6 was reviewed externally by Grok on 2026-04-24 — no critical or high-severity findings. Full audit and per-recommendation disposition: [`docs/reviews/2026-04-24-grok-audit.md`](docs/reviews/2026-04-24-grok-audit.md).

## Privacy

What MyPi stores on the device:

- **Keychain** (`kSecAttrAccessibleWhenUnlocked`, bundle-scoped, no sharing groups): per-site API keys and pinned TLS certificate fingerprints. A UserDefaults fallback exists in simulator builds only (the simulator Keychain rejects writes without an entitlement); device builds use the Keychain and nothing else.
- **`~/Library/Caches/net.myssdomain.mypi/`** (complete file protection — encrypted while the device is locked): the most recent Dashboard summary / history / top / sync payload and the first page of Query Log results per site. This includes the client IPs and domain names visible to your Pi-hole server. Cache files are cleared when the site is deleted.
- **`Documents/sites.json`**: site metadata — display name, base URL, self-signed flag, sort order. API keys are never written here.

What MyPi does **not** do: no analytics, no telemetry, no third-party SDKs, no crash reporters. TLS pinning cannot be bypassed from the UI once a cert is pinned, and the API key is only ever transmitted via the `X-API-Key` request header.

## Version

Current release: **0.5.1** — see [`VERSION`](VERSION) and [`CHANGELOG.md`](CHANGELOG.md).

## Privacy Policy

Live at <https://theojamesvibes.github.io/mypi-ios/privacy> once GitHub Pages is enabled on the `/docs` folder (Settings → Pages → deploy from branch `main`, folder `/docs`). Source in [`docs/privacy.md`](docs/privacy.md).

## Ownership & License

**MyPi**, the **MyPi Companion** iOS app, and the [MyPi server](https://github.com/theojamesvibes/mypi) are products of **TIA Partners, LLC** — see <https://www.tia-partners.com/#apps>. The same entity owns the MyPi brand, the App Store listing, and these repositories; there is no third-party brand involved. Licensed under the MIT License (see [`LICENSE`](LICENSE)).
