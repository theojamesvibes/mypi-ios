# Changelog

All notable changes to MyPi iOS are documented here.

---

## [Unreleased]

---

## [0.5.1] — 2026-12-20

Review of 0.5.0 against Xcode 27.3 / iOS 27.3 and MyPi server 2.8.12, plus a security pass. No new features.

### Security

- **Server responses and the API key no longer reach the system URL cache.** The URL session used the default configuration, under which iOS may store each response in `Library/Caches/<bundle id>/Cache.db` together with the request that fetched it — request headers included, so the `X-API-Key` value — with weaker file protection than the app's own cache. The session is now ephemeral with no URL cache, cookie store or credential store, and anything an earlier version left in the system cache is deleted at launch.
- **Redirects to another origin are refused.** URLSession copies request headers onto a redirected request, so a redirect to a different host, port or scheme would have carried the API key with it. Only same-origin HTTPS redirects are followed now.
- **Requests are HTTPS-only in the app itself**, not just by App Transport Security: an `http://` site is refused before a request (and the key) is handed to the loader.
- **The UserDefaults fallback for secrets is compiled into simulator builds only.** It existed for unsigned simulator runs and was never reached on a signed device build; now the code is not present in a device build at all.
- CI: GitHub Actions are pinned to commit SHAs, workflows run with a read-only token, and the archive workflow keeps only the debug symbols as an artifact instead of the whole signed archive (artifacts of a public repository can be downloaded by any signed-in GitHub user).
- Repository: secret scanning with push protection and private vulnerability reporting are switched on; `SECURITY.md` added.

### Changed

- `DBBUSY` queries are drawn as blocked, matching MyPi server 2.8.9+ (whose blocked set is now exactly Pi-hole FTL's own), so a row's icon agrees with the server's Blocked filter and totals.
- Built and tested with Xcode 27.3 on the iOS 27.3 simulator. Replaced the two `Text + Text` concatenations deprecated since iOS 26 (the "… ago" and "last seen …" labels) with interpolation; the build is warning-free against an iOS 27 deployment target as well as the shipping iOS 18 one.
- CI builds and tests on both the Xcode 26 and Xcode 27 runner images; the App Store archive is built with the newest released Xcode on the Xcode 27 image.

### Fixed

- README "Current release" still said 0.2.1.

---

## [0.5.0] — 2026-11-18

### Added

- **Tap any Query Log row to see the full query.** A detail sheet shows everything the server holds for that lookup: the full (selectable) domain, exact time with seconds, DNS record type, raw Pi-hole status, reply type, reply time, the client's name and IP, and the Pi-hole that answered — each with a plain-English explanation where the raw value is cryptic (e.g. `GRAVITY_CNAME`, `NODATA`, `HTTPS`). The record type, reply type and reply time were already in the server's `/api/queries` response (they are columns on the web Query Log); the app simply wasn't decoding them. Long-press any value to copy it.
- **Allow/deny-list status and "which list blocked this?" in the detail sheet.** Mirrors the read-only half of the web Query Log's *Manage domain* dialog: whether the domain is on the allow or deny list (`/api/domains/status/{domain}`), and for blocked queries the adlist / deny entries that match it, with the Security badge and a "blocked N times in this range" figure (`/api/domains/blocklists/{domain}`, MyPi server 2.6.0+ — the section is simply omitted on older servers). Both are GETs and work with a read-only API key. The blocklist lookup is only made for blocked queries, since it costs the server a live search on the master Pi-hole. Allow/block *actions* stay on the web UI — the app remains read-only.
- **Drill down by domain or client.** "Show Queries for This Domain" / "Show Queries from This Client" in the detail sheet, and tapping a row in Unique Clients, narrow the log with the server's `domain=` / `client=` filters — the same ones behind the Domain and Client boxes on the web Query Log — so the result covers every page rather than only the rows already loaded. Active drill-downs appear as removable chips next to Filter / When / Device.
- **Result count** above the list ("1,234 queries"), as on the web Query Log; while searching it shows how many of the loaded rows match.
- Rows now show the DNS record type and, for queries from earlier days (48h / 7d / 30d ranges), the date as well as the time. Times include seconds.
- Launch-argument hooks for automated screenshots: `-mypi-initial-tab querylog|settings`, `-mypi-scroll-to chart|donut|toplists`, and `-mypi-open-query <row>` (opens the detail sheet for that row). No effect without the arguments.

### Fixed

- **View-model state was being mutated off the main thread.** `AppState`, `DashboardViewModel` and `QueryLogViewModel` were plain `@Observable` classes with `async` methods, which Swift runs on a background executor — so every fetch wrote UI state (the query list, the dashboard payloads, connection states) concurrently with SwiftUI reading it on the main thread. All three, plus `NetworkMonitor`, are now `@MainActor`; requests and JSON decoding still run off the main thread inside `APIClient`. This also clears the 49 strict-concurrency warnings the build was emitting.
- **Changing a Query Log filter while a request was in flight could show the wrong rows.** A slow response for the previous filter could land after the response for the current one, replacing the list — and was then written to the disk cache under the *new* filter's key. Each reset now carries a generation token and stale responses are dropped; requests are applied and cached against the filters they were issued with. Several filters changing at once are coalesced into one request.
- **A single query with a null domain, client or status emptied the whole Query Log.** The server schema allows those fields to be null, but the app decoded them as required, so one such row failed the decode of the entire page. They now decode as empty and the row renders with a placeholder.
- **A failed "load more" skipped a page for good.** The page counter was advanced before the request, so a failure left a permanent gap, and the spinner sat at the bottom of the list forever. The counter now advances only on success and the footer shows the error with a Try Again button.
- **Duplicate rows while scrolling a live log.** The log is newest-first and keeps growing, so by the time the next page is requested rows have shifted and a page can repeat entries from the one before. Repeats are now dropped (duplicate row identities also made the list misbehave).
- **Infinite scroll could stall** if the bottom spinner came on screen while a refresh was already running; it now re-arms when that request finishes.
- Switching the Query Log filter while the server is unreachable no longer leaves the previous filter's rows on screen under the new chips — the cached page for the new filter is shown if there is one, otherwise the error.
- Switching the dashboard time range while a fetch was in flight could briefly publish (and cache) the previous range's data.
- Blocked queries reported with Pi-hole v6's newer status names (`DENYLIST`, `DENYLIST_CNAME`, `EXTERNAL_BLOCKED_NXRA`, `EXTERNAL_BLOCKED_EDE15`, `SPECIAL_DOMAIN`) are now drawn as blocked instead of permitted. Statuses with no final answer (`IN_PROGRESS`, `DBBUSY`, unknown) get a neutral icon rather than a green check.
- Demo mode now pages the sample query log like a real server (previously page 2 came back empty with a total of 0), and its Blocked / Permitted filters keep each domain's real status.

### Security

- **Domains from the query log are validated before being used in a request path.** A logged "domain" is whatever a device on the network chose to look up, so it is untrusted input; only the server's own accepted alphabet is allowed through to the new domain lookups, and names that could escape the path segment (`..`, `/`, `?`, `#`, …) are refused client-side.
- **Query-string values are now strictly percent-encoded** (`&`, `=`, `+`, `#` included), so a filter value can't add or truncate parameters. The multi-site slug is encoded into its path segment the same way.
- **The disk cache is written with complete file protection.** Cached pages include domains looked up and client names/IPs; they are now encrypted whenever the device is locked rather than only until first unlock.
- **The TOFU certificate probe detaches its capture handler when it finishes**, so a draft client that was allowed to see an unverified certificate goes straight back to failing closed. The three copies of the probe (setup, edit, re-pin) now share one implementation, which also removes a data race on the captured fingerprint.
- Server-supplied error text shown in the UI is capped at 300 characters.

---

## [0.4.0] — 2026-07-18

### Added

- **Interactive Query Activity chart with three modes.** The dashboard's activity chart doubled in height on iPhone (80 → 160 pt), gained readable sparse axes (4 time labels, 3 compact count labels), and drag/tap scrubbing with a snap-to-bucket annotation showing the bucket's time, permitted/blocked counts, and blocked share. A segmented control switches between **All** (the existing permitted/blocked stack), **Blocked %** (a derived trend line of the blocked share per bucket — no extra requests; idle buckets are skipped rather than plotted as fake 0%), and **By Device** (bars stacked per Pi-hole instance in each device's server-assigned color, shown only on servers with more than one device). Per-device series are fetched on demand via `instance_id` on `/api/stats/history` — one call per device, only while the mode is active, refreshed with each poll and dropped when the user leaves the mode. The selected mode persists across launches. Marks are clipped to the plot area (previously edge buckets could draw outside the chart).
- **Query Types donut on iPhone.** Previously iPad-only; now shown between the activity chart and the top lists.
- **Top lists read as bar charts.** Top Blocked / Top Permitted / Top Clients rows draw a proportional tinted bar behind each row (relative to the list's largest count), on both iPhone and iPad, so relative magnitude is visible at a glance without extra vertical space.
- **Second demo device.** Demo mode now simulates two Pi-holes ("Pi-hole (Demo)" + "Bedroom Pi-hole") with per-device curves that sum exactly to the total and a time-varying blocked ratio, so By Device, Blocked %, and the Query Log Device chip are all demoable. Launch-argument hooks (`-mypi-keep-demo`, `-activityChartMode <mode>`) allow automated tooling to screenshot demo screens headlessly.
- **Query Log can now filter by a specific Pi-hole device**, matching the instance dropdown on the MyPi web Query Log. A new "Device" chip (shown when the server has more than one Pi-hole) lists the active instances from `/api/instances` and passes `instance_id` to `/api/queries` and `/api/queries/clients`, so both the query list and the Unique Clients drill-down are filtered server-side. Works with multi-site routing (`/api/sites/{slug}/instances`) and degrades gracefully on servers without the endpoint (the chip just stays hidden). Cached pages are keyed per-device; the filter-chip row now scrolls horizontally so a long device name can't crowd out the other chips.

---

## [0.3.3] — 2026-07-13

### Changed

- **Modernized the certificate-chain API in `TLSDelegate`.** Replaced the deprecated `SecTrustGetCertificateAtIndex` with `SecTrustCopyCertificateChain` for extracting the leaf certificate during self-signed pin evaluation. No behavior change; clears the deprecation warning. This is the App Store submission build for the 0.3.2 security fix (0.3.2 itself was a repo-only release).

---

## [0.3.2] — 2026-07-13

### Security

- **Closed a fail-open TLS state: a site saved with "Allow self-signed" but no pinned fingerprint accepted any certificate.** The unpinned-accept branch in `TLSDelegate` exists for the TOFU probe (which only ever issues the unauthenticated `/api/health` request), but the state could be *persisted*: if the toggle was on while the server's certificate actually passed OS trust, setup and edit both saved `allowSelfSigned=true` with no pin, and every later authenticated request — API key attached — silently accepted whatever certificate was presented. Fixed in three layers: (1) all commit paths now persist self-signed mode only together with a pinned fingerprint, so an OS-trusted server is saved as a plain fully-validated HTTPS site (matching what the code's own comment already claimed); (2) `TLSDelegate` now fails closed — an unpinned connection is only accepted when a TOFU capture handler is attached, i.e. during the explicit trust-prompt flows, and is cancelled otherwise; (3) `Site` decoding self-heals pre-0.3.2 rows in the bad state back to OS trust on load, so affected sites keep working against their OS-trusted servers instead of failing under the new closed behavior. Found while verifying an external (Grok) audit of 0.3.1, which had passed the TLS layer as "no UI bypass once pinned" — true, but the gap was in the not-yet-pinned state.

### Fixed

- **Editing a site now clears a stale Keychain fingerprint whenever the saved state has no pin** (previously only when the self-signed toggle was off), so a TOFU rerun that lands on an OS-trusted certificate no longer leaves the old pin behind in the Keychain.

---

## [0.3.1] — 2026-06-30

### Fixed

- **iPad Dashboard top-lists row mis-rendered when a column had few entries.** The three top-list cards (Top Permitted / Top Blocked / Top Clients) were laid out in a `LazyVGrid` whose flexible columns default to centered vertical alignment, so a short card (e.g. only 4 blocked domains) floated centered between its taller neighbors and sized only to its own content instead of matching the row. Switched the row to an `HStack(alignment: .top)` with each card expanding to fill the row height (`maxHeight: .infinity`, `.topLeading`), so all three boxes are now equal-height and top-justified regardless of how many entries each holds. iPad-only layout change; no behavior change.

### Changed

- **Bumped GitHub Actions to current majors.** `actions/checkout@v5` → `@v6` → `@v7` and `actions/upload-artifact@v6` → `@v7` (Dependabot #2, #3, #4). CI-only; no app behavior change.

---

## [0.3.0] — 2026-06-10

### Changed

- **Reworked the multi-site picker into a multi-select checklist.** When setup connects to a multi-site MyPi server (≥ 2 sites from `GET /api/sites`), the picker now lists every backend site with a tappable checkmark and a single **Add** button, replacing the old three-way prompt (Use Main only / Pick one / Add all). Main is pre-selected so the common "just add this server" case is still one tap, but the user can tick any combination of additional sites and add them all at once — each becomes its own switchable entry. Selecting only Main keeps the clean server name (routed through `/api/sites/{main-slug}/...`); selecting more suffixes each entry with its backend-site name. The same checklist now backs the post-setup **Discover Other Sites on This Server** flow in `SiteFormView`, so adding several siblings later is one pass instead of one-at-a-time. Internally, `MyPiSitePicker` hands the caller the raw `[MyPiSite]` selection (via `onAdd`); the old `Choice` enum and `hidesMainOnlyOption` flag are gone.

- **Standardized brand ownership on TIA Partners, LLC to clear App Review Guideline 4.1(b) (Copycats).** App Review rejected build 0.2.2 because the app is branded "MyPi" while our public identity was fragmented across four names for one owner (App Store account `TIA Partners, LLC`, App Store copyright `theojamesvibes`, `LICENSE` `Theo James`, GitHub `theojamesvibes`) — so a reviewer couldn't verify we own the MyPi brand and read it as an unauthorized third-party brand. Aligned everything on the App Store account holder: `LICENSE` copyright → `TIA Partners, LLC`, a new **Ownership & License** section in the README tying MyPi → TIA Partners, LLC, the App Store copyright field in `docs/appstore-metadata.md` → `© 2026 TIA Partners, LLC`, and a **Settings → About** screen line naming the developer (TIA Partners, LLC) with a link to tia-partners.com. Resolution runbook and Resolution Center reply: `docs/appstore-41b-copycats-response.md`. The About-screen text is the only binary change; the rest is metadata/docs and is typically resolved by replying in Resolution Center without a new build.

- **Corrected `actions/upload-artifact` to v6.** `@v5` — which shipped in 0.2.2 — still runs on Node 20; `@v6` is the first Node 24 major. CI-only follow-up that landed after the 0.2.2 build.

---

## [0.2.2] — 2026-05-31

The build submitted to App Review (commit `b5973e1`).

### Fixed

- **Archive workflow rejected at upload with "This app was built with the iOS 18.5 SDK."** The `Select Xcode` step in `archive.yml` pointed at the runner's default `/Applications/Xcode.app`, which resolves to Xcode 16.x (iOS 18.5 SDK) on `macos-latest`. App Store Connect now requires the iOS 26 SDK (Xcode 26+). The step now selects the newest installed `Xcode_26*.app`, fails loudly listing the available Xcodes if none is present, and prints the selected Xcode version and iOS SDK for confirmation. CI-only change; no app behavior change.

- **Cold-launch Dashboard hang on first upgrade to 0.2.1 against a multi-site MyPi server.** The 0.2.1 nil-slug migration in `AppState.migrateLegacyNilSlugs` calls `updateSite`, which invalidates the active `DashboardViewModel` and creates a fresh one — but the SwiftUI view identity at `ContentView.swift` was `DashboardView(vm: vm).id(vm.site.id)`, and the site UUID stays stable across migration (only the slug/name fields change). SwiftUI therefore updated the view in place instead of re-mounting, so `.onAppear { vm.start() }` never fired on the replacement VM and the Dashboard stayed on the loading spinner indefinitely. Switching to Query Log and back unblocked it because `UIPageViewController` re-adds the child VC's view on tab return, which re-fires `.onAppear`. Same latent bug existed on the Query Log tab. Fix: include the slug in both views' `.id(...)` so the migration's slug change flips the identity, triggering a re-mount and a fresh `vm.start()`. One-time-per-device bug, only on first launch after upgrading to 0.2.1 against a multi-site server.

### Changed

- **Bumped GitHub Actions to Node 24 runtimes.** `actions/checkout@v4` → `@v5` (both workflows) and `actions/upload-artifact@v4` → `@v5`, ahead of GitHub forcing Node 24 on 2026-06-16 and removing Node 20 on 2026-09-16. (`upload-artifact@v5` was later corrected to `@v6` — see Unreleased.) CI-only.

---

## [0.2.1] — 2026-04-24

### Fixed

- **Main-only iOS Sites against multi-site MyPi servers were showing every site's Pi-hole instances mixed together.** The `/api/stats/summary` legacy alias is implemented server-side as cross-site aggregation (`site_id=None → all active instances across every site`), not Main-only as the design doc had implied. So an iOS Site with `mypiSiteSlug = nil` against a multi-site server saw the aggregate, not Main's data.
  - **For new sites:** the SetupSheet's "Use Main only" choice now resolves Main from the discovered site list and stores its slug. Routing then goes through `/api/sites/{main-slug}/...`, which the server scopes correctly. The user's chosen server name stays clean (no `– Main` suffix) on this path so the switcher entry doesn't get visually heavier than it needs to be.
  - **For sites already on disk:** `AppState.init` kicks off a background pass after launch — for each non-demo site with no slug, it probes `/api/sites`; if the server returns ≥ 2 sites, it adopts Main's slug and name in place. One-time, transparent, runs through the existing `updateSite` path so the per-site `APIClient` and view models reset cleanly. Single-site / legacy / unreachable servers are left alone — the legacy alias is correct for them, and the migration is a no-op.

---

## [0.2.0] — 2026-04-24

First minor-version bump — adds support for the multi-site backend feature shipping in MyPi 1.11.

### Added

- **Multi-site backend support.** A single MyPi server can now host up to ten "backend sites," each with its own collection of Pi-hole instances. The iOS app understands this without changing how users think about its own site list — the existing iOS Site abstraction stays one-MyPi-server-per-entry, with two new optional fields (`mypiSiteSlug`, `mypiSiteName`) carrying the backend-site identity.
  - **Default behavior (no slug):** legacy un-prefixed routes (`/api/stats/summary`, etc.) — server resolves to its Main site automatically. Existing iOS Sites configured against a server that later upgrades to multi-site keep working with zero changes; they just see Main's data.
  - **Per-backend-site routing (with slug):** `APIClient` rewrites every site-scoped request to `/api/sites/{slug}/...`. `/api/health` and `/api/sites` stay server-global and aren't rewritten. URLSession follows the server's slug-history 301s automatically when a backend slug is renamed, so no client-side migration is needed.
- **`MyPiSitePicker` sheet** — three-way choice presented when the SetupSheet detects a multi-site server (≥ 2 entries from `GET /api/sites`):
  1. **Use Main only** (recommended default — saves with `mypiSiteSlug = nil`)
  2. **Pick one specific site** — saves with the chosen slug
  3. **Add all N sites** — creates one iOS Site per backend site, activates Main, leaves the rest secondary in `sortOrder`
  Single-site / legacy servers (`/api/sites` returns 404, empty array, or a single row) bypass the picker entirely — their setup flow is unchanged.
- **Discover Other Sites on This Server** action in `SiteFormView`. Re-fetches `/api/sites`, filters out backend sites already configured under the same URL, and presents `MyPiSitePicker` (with the Main-only option hidden) so users who originally chose Main can pull in siblings later. Failed fetches are interpreted as "single-site server" and surfaced as a soft note rather than an error.
- **Connection card → MyPi Site row** in Settings and SiteFormView's Server section, shown only when `mypiSiteSlug` is set. Displays the friendly name plus the slug in monospaced caption type. Site switcher entries created via the multi-site path are auto-named `"{server} – {backend site}"` so the dropdown is unambiguous on devices with both Main and a sibling configured.
- **`MyPiSite` model** — decoded shape of `GET /api/sites` (id, name, slug, isMain, isActive, sortOrder, instanceCount, activeInstanceCount, createdAt). Hashable + Identifiable for use in pickers.

### Changed

- **`Site.init(from:)`** decodes the new `mypiSiteSlug` / `mypiSiteName` fields with `decodeIfPresent`, so existing `sites.json` from 0.1.x keeps loading cleanly without a migration. Memberwise `init` adds the two as optional defaulted parameters.
- **`SiteFormView.commit`** now preserves `mypiSiteSlug` and `mypiSiteName` on edit, fixing the same drop-on-the-floor pattern that bit `isDemo` in 0.1.6.

### Server compatibility

- Built against MyPi `1.11.0-dev.x` (multi-site branch). Works against earlier server versions — `/api/sites` returns 404, the SetupSheet treats that as "legacy server, save normally," and every other API call uses the unchanged legacy path.

---

## [0.1.10] — 2026-04-24

### Added

- **Appearance preference (Light / Dark / System).** New `AppColorScheme` enum persisted via `@AppStorage("appColorScheme")`; `ContentView` reads it and applies `.preferredColorScheme(theme.colorScheme)` at the root so splash, sheets, and tab content all follow the choice. `AppSettingsView` gains an **Appearance** section with a Picker. `.system` returns `nil` from `colorScheme`, which means "defer to the OS" — the default behavior — and selecting Light or Dark forces the scheme across the whole hierarchy without individual views needing to know about it.
- **`docs/appstore-metadata.md`** — draft of every copy-paste field App Store Connect asks for on submission: name, subtitle, description, keywords, promotional text, review notes, App Privacy questionnaire answers, screenshots checklist, and a submission-day runbook. Ready to lift verbatim the moment the Developer Program activates.

---

## [0.1.9] — 2026-04-24

Response to the external Grok architecture + security audit of 0.1.6 (filed at [`docs/reviews/2026-04-24-grok-audit.md`](docs/reviews/2026-04-24-grok-audit.md) with per-recommendation disposition). No critical findings from that review; this release folds in the small-but-worth-it suggestions.

### Added

- **Re-pin Certificate** button on the Settings TLS row for self-signed sites. Reruns a one-shot TOFU handshake against the live server (temporary `APIClient` with `allowSelfSigned: true` and no pin, captures the presented leaf via `TLSDelegate.onUntrustedCertificate`), shows the new SHA-256 fingerprint in `CertTrustSheet`, and on explicit approval writes the new pin to Keychain via `AppState.updateSite`. Covers legitimate server-cert rotation without forcing a delete + re-add. Hidden on demo sites (no real cert to pin) and on sites that aren't self-signed.
- **Read-only API key hint** in the `SetupSheet` API Key section footer. Least-privilege nudge since the app only ever reads data — a read-only key is sufficient and limits blast radius if the key is disclosed.
- **README Security section** (distinct from Privacy) documenting Keychain scope + accessibility class, TOFU pin behavior, strict ATS, and the clean-on-delete guarantees. Linked to the Grok audit for anyone who wants the outside-review context.
- **`docs/reviews/2026-04-24-grok-audit.md`** — full audit text plus a per-recommendation "implemented / deferred / declined with reason" table.

### Fixed

- **iPad Query Types donut legend wraps to two lines.** `Forwarded`, `Cached`, and `Blocked` were pushing the percent column and wrapping the label onto a second line because the legend fought a `Spacer()` for width in the ~130pt iPad card slot. Switched to a two-column `Grid` with `lineLimit(1)` + `minimumScaleFactor(0.85)` on the label: percents line up cleanly on the right, labels stay single-line even on the narrowest card size, and at worst the label shrinks 15% which is imperceptible.

---

## [0.1.8] — 2026-04-24

### Added

- **`DemoModeBanner`** — visible indicator shown above every tab's content when the active site is a demo site. Reads "Demo Mode · Showing sample data · Close the app to exit." Wired into Dashboard (phone + iPad layouts), Query Log, and a top-of-form section in Settings. Keeps demo state unambiguous and documents the exit path.
- **Demo mode is session-scoped** — `AppState.init` now sweeps every `isDemo` site on cold launch (via `SiteStore.delete`, which already handles the Keychain + disk-cache cleanup from 0.1.3). Force-quitting the app from the app switcher is the "exit demo mode" affordance — on next launch the demo site is gone and, if it was the only site, the SetupSheet reappears with **Try Demo Mode** ready to go again. Backgrounding and returning does *not* reset — `AppState` stays alive in that case, so a background → foreground cycle keeps you in demo mode as expected.

### Changed

- **`Try Demo Mode` activates the new site.** `AppState.addSite` only auto-selects when no site was previously active; `SetupSheet.addDemoSite` now also sets `activeSiteIndex` to the demo site so a device with existing real sites lands directly on the demo rather than having it appear silently at the end of the site list.

---

## [0.1.7] — 2026-04-24

### Fixed

- **Demo mode actually uses the bundled fixtures now.** `SiteStore.save` reconstructed every incoming `Site` into a new struct to stamp `sortOrder`, but its constructor call didn't pass `isDemo`, so the flag silently reverted to `false` before hitting disk — then `APIClient` saw a "real" site and tried to reach `demo.mypi.invalid` over the network. `SiteStore.delete`'s renumber pass had the same drop-on-the-floor bug, and `SiteFormView.commit` would flip a demo site to "real" on any edit. All three paths now mutate the existing `Site` (setting just the fields that need changing) instead of reconstructing it, which is future-proof against every subsequent new field.
- **Self-heal for already-borked demo sites on disk.** Anyone who tapped **Try Demo Mode** on 0.1.6 has a persisted site with `isDemo: false` and `baseURL: https://demo.mypi.invalid`. `Site.init(from:)` now flips `isDemo` back to `true` on load for any site whose host matches `demo.mypi.invalid` — the `.invalid` TLD is reserved by RFC 2606 and can never resolve on the real internet, so this is safe to coerce. No manual delete + re-add required; just update and the demo site starts working.

---

## [0.1.6] — 2026-04-24

App Store submission prep. Everything that can land pre-approval so the
repo is shovel-ready once the Developer Program activates.

### Added

- **Splash screen** on initial launch — `SplashView` shows the app logo plus "MyPi Companion v{version}" centered, held for 2 seconds over a matched background color, then fades to the main UI. `@State` in `ContentView` means once-per-launch: backgrounding and returning keeps it dismissed.
- **Branded launch screen.** `UILaunchScreen` now references a new `LaunchBackground` color asset (white light / black dark) instead of emitting a default gray flash. Same canvas as `SplashView`, so the OS → SwiftUI handoff is seamless.
- **`AppLogo` image asset** (reuses the 1024×1024 app icon) for use in `SplashView` and anywhere else the logo needs to appear in-app.
- **Demo mode on new install.** SetupSheet gets a "Try Demo Mode" button that creates a synthetic site with the RFC 2606 invalid URL `https://demo.mypi.invalid` and `isDemo = true`. The new `DemoData` module provides Pi-hole-shaped fixtures for every endpoint (summary / history / top / queries / clients / sync / health), scaled roughly by `TimeRange` so the chart still looks alive when users switch ranges. `APIClient` short-circuits to `DemoData` when `site.isDemo`; no network, no Keychain, no API key. Primary use cases: App Store reviewers who don't have a MyPi server, and users exploring the app before committing to a real setup.
- **Privacy policy** at [`docs/privacy.md`](docs/privacy.md). Formatted for GitHub Pages deployment from the `/docs` folder, hosted at `https://theojamesvibes.github.io/mypi-ios/privacy` once Pages is enabled.
- **Archive workflow** at `.github/workflows/archive.yml`. Manually dispatched, imports a distribution cert + provisioning profile from secrets, builds the Release archive, exports an IPA with `method = app-store-connect`, and uploads via `xcrun altool` with an App Store Connect API key. All secret names are documented at the top of the file; the workflow doesn't actually run until they're populated post-approval.
- **`Site.isDemo: Bool`** field with a backward-compatible `init(from decoder:)` that decodes `isDemo` if present and defaults to `false` otherwise — existing `sites.json` from 0.1.5 and earlier keeps decoding cleanly without a one-shot migration.

### Changed

- **`ITSAppUsesNonExemptEncryption = false`** in `Info.plist` (via `project.yml` `info.properties`). The app only uses HTTPS through `URLSession` (standard TLS, no custom cryptography), which qualifies as exempt. Declaring this up-front skips the App Store Connect export-compliance questionnaire on every upload.
- **Network / Keychain guards skipped for demo sites.** `AppState.probe(site:)` and `DashboardViewModel.fetchAll` both pass straight through the connectivity check when `site.isDemo`, otherwise a device going offline would park the demo site in `.offline` even though its "server" is always local.
- **Splash z-indexed over the root** via `ZStack` — the sites-empty onboarding sheet is still auto-presented underneath, so when splash fades the user lands on the setup sheet with `Try Demo Mode` visible immediately.

---

## [0.1.5] — 2026-04-24

### Fixed

- **Settings tab transition is finally consistent** with Dashboard ↔ Query Log. The 0.1.3 attempt (switching to `TabView(.page)`) slid smoothly for ScrollView/List-backed tabs but snapped instantly into the Form-backed Settings tab — SwiftUI's `TabView(.page)` animation dispatch interacts inconsistently with `Form` children regardless of how the selection mutation is wrapped (verified after 0.1.4's tap-animation + probe-gating fixes didn't land). 0.1.5 replaces SwiftUI's page-style `TabView` with a `UIPageViewController`-backed `PagingTabContainer` (`UIViewControllerRepresentable`). Every tab gets the same native spring slide on both swipe and tap because `setViewControllers(_:direction:animated:true)` is now the only code path that moves between tabs. The wrapper caches `UIHostingController`s by index (so UIPageViewController's `viewControllerBefore/After` callbacks return stable neighbours) and pushes fresh SwiftUI state into each cached host on every parent re-evaluation so site switches propagate without leaking stale VMs into the paged children.

---

## [0.1.4] — 2026-04-24

### Added

- **`PrivacyInfo.xcprivacy`** privacy manifest at the app bundle root. Declares `NSPrivacyTracking = false`, an empty `NSPrivacyTrackingDomains`, and an empty `NSPrivacyCollectedDataTypes` (nothing leaves the device). Also declares the required-reason usage of `UserDefaults` (category `NSPrivacyAccessedAPICategoryUserDefaults`, reason **CA92.1** — "access user defaults to read or write information that is only accessible to the app itself") which covers the `KeychainStore` UserDefaults fallback. Sets the submission up to pass Apple's automated manifest check.
- **`SitesLoadErrorView`** — dedicated recovery screen shown when `SiteStore.load()` throws at launch. Previously a corrupted `sites.json` silently returned `[]` and dropped the user into the onboarding flow, which felt like their sites had vanished and invited them to overwrite the salvageable file. The screen explains what happened and tells them the recovery path (delete + reinstall) without offering a destructive one-tap "reset" that could eat recoverable data.

### Changed

- **`SiteStore.load()` now throws** on decode failure. Missing file is still the fresh-install happy path (returns `[]` cleanly). Callers that write to the file (`save` / `delete`) use a private `loadQuiet()` that falls back to `[]` on error — rewriting from scratch is still worse than propagating a mid-flow error, so the recovery is "start from empty" only in the mutation path; the read path in `AppState.init` is the one that surfaces the error to the user via `loadError`.

### Fixed

- **Settings tab transition no longer flashes abruptly.** Two causes: (1) the `withAnimation(.easeInOut(duration: 0.28))` wrapper on bottom-tab taps was forcing SwiftUI to cross-fade Settings (whose `Form` root doesn't slide as cleanly as the ScrollView roots under Dashboard / Query Log), fighting `TabView(.page)`'s native spring; (2) `AppSettingsView`'s `.task { probe(site:) }` fired on every tab re-appear, flipping `connectionStates[site]` to `.probing` and then back to `.connected` mid-transition, which re-rendered the Form while it was still sliding in. The tap handler now mutates `selected` directly and lets the `.page` style's spring drive the slide; Settings now tracks `lastProbedSiteID` so the on-appear probe only runs once per active-site change, with pull-to-refresh still available for an explicit fresh probe.

---

## [0.1.3] — 2026-04-24

### Changed

- **Interactive sliding tab transitions** — Dashboard / Query Log / Settings now page horizontally with a real interactive swipe (half-swipe peek, spring snap) instead of the instant cross-fade the old `.sidebarAdaptable` `TabView` emitted on selection change. Backed by `TabView(.page(indexDisplayMode: .never))` (UIPageViewController under the hood), with a custom `BottomTabBar` replacing the chrome that `.page` style strips. Tap-to-switch animates with the same curve so taps and swipes feel identical.
- **Swipe enabled on iPad.** The previous iPhone-only swipe existed because `.sidebarAdaptable` put a sidebar on iPad and the sidebar's own horizontal drag conflicted. With `.page` style and the unified bottom bar there's no sidebar to fight, so iPad gets the same swipe behavior as iPhone. The old manual `DragGesture` in `ContentView` is removed — `UIPageViewController` handles paging natively, including interactive drag-from-mid-swipe cancellation.
- **User-facing error messages sanitized.** A new `ErrorMessage.userFacing(_:)` helper maps `URLError` codes to plain-English strings ("The device is offline", "Couldn't find the server — check the URL", etc.) and passes `APIError.detail` through unchanged. Replaces raw `error.localizedDescription` in the SetupSheet form, SiteFormView edit form, QueryLogViewModel error state, and the Dashboard cold-failure view. Error banners in the `SiteStatusBanner` and Settings Connection panel still use the richer underlying description because that's where diagnostic detail is valuable.

### Fixed

- **Orphaned cache files on site delete.** `SiteStore.delete(id:)` only cleaned up the three legacy `dashboard-*` cache keys. The disk cache expanded in 0.1.2 to include `-sync` and a set of `querylog-*` files per filter × time-range; those leaked after a site was removed. Added `DiskCache.deleteAll(withPrefix:)` that enumerates the cache directory and sweeps every file whose sanitized name starts with the given prefix, and `SiteStore.delete` now calls it for both `dashboard-{id}` and `querylog-{id}`.
- **Silent Keychain write failures.** `KeychainStore.saveAPIKey` / `saveCertFingerprint` used to ignore any `SecItemAdd` status other than success or `errSecMissingEntitlement`, so transient failures (e.g. first-unlock timing on a real device) could lose the secret without the UI ever knowing. Both now `throw KeychainError.writeFailed(OSStatus)` for unexpected statuses; SetupSheet and SiteFormView surface the error in the form's red banner and refuse to persist the `Site` record if its secrets couldn't be stored — no more un-authenticatable zombie sites.
- **Self-signed edit path skipped TOFU.** `SiteFormView.save` previously used the stored pin verbatim even after the user changed the URL or flipped "Allow self-signed certificate" back on, which would either accept a cert from the wrong host or cancel every request with a pin mismatch. The form now detects those changes (`retrustRequired`), warns the user inline, and routes Save through a fresh TOFU handshake (`runTOFU` → `CertTrustSheet` → `commitAfterTrust`). Turning self-signed off also clears any stale pin from the Keychain. The SetupSheet path already did this correctly on site creation; this closes the gap on edits.
- **NetworkMonitor launch-race.** `isConnected` defaulted to `true` before `NWPathMonitor`'s first callback fired, so a fetch that raced the first path update could slip past the offline guard. Now defaults to `false` — the monitor flips it to `true` in its path-update handler as soon as the device is confirmed online.

---

## [0.1.2] — 2026-04-21

### Added

- **Per-site view model cache** — Dashboard and Query Log view models now persist per site for the lifetime of the app. Switching sites reveals the other site's in-memory state instantly instead of tearing everything down and refetching. Each view is pinned with `.id(site.id)` so SwiftUI fires the correct `.onAppear` / `.onDisappear` pair when the active site changes, so the replaced poll task actually stops.
- **Expanded offline cache** — `loadCachedThenFetch()` now hydrates `history`, `top`, and `syncStatus` from disk in addition to `summary`, and Query Log persists the first page of queries / clients per filter+range. A cold launch against an unreachable site renders the last-known dashboard + query log instead of a spinning wheel.
- **`LastUpdatedLabel`** — always-visible "Updated X ago" label at the top of Dashboard and Query Log. Separate from the existing `StaleDataBanner`, which stays red-and-alarming for the >2× poll-interval case. Gives the user a neutral freshness signal on every pull-to-refresh.
- **`SiteStatusBanner`** — shown on Dashboard and Query Log when `connectionStates[activeSite]` is anything other than `.connected` / `.unknown` / `.probing`. Message reads e.g. "'Home' is currently unreachable — retrying every 60s". The retry cadence is the Dashboard VM's effective poll interval (including failure backoff), so the user sees the real next-attempt time as the backoff doubles.
- **`currentPollIntervalSeconds`** on `DashboardViewModel` — exposes the live `staleThresholdSeconds/2 × backoff` cadence so the banner and future diagnostics can read it without having to replicate the formula.

### Changed

- **Query Log search covers every field** — the search bar is now just labeled "Search" and filters locally across `domain`, `client_ip`, `client_name`, `status`, and `instance_name`. Replaces the previous server-side `?domain=` filter that only matched domains and left "Search domains" as the permanent placeholder. Local filtering means the search covers whatever pages have been loaded; the "load more" sentinel is hidden while a search is active because paginating against the server can't expand a local match set.
- **Query Log refresh failures don't replace the list** — a failed fetch with existing rows keeps the rows visible (and the pull-to-refresh gesture attached) instead of swapping in `ErrorView`. ErrorView only appears on a cold load with no cached data. Mirrors what the Dashboard already does and matches the user expectation that refresh on an unreachable site shouldn't destroy what's on screen.
- **`QueryEntry`, `ClientSummary`, `SyncStatus`, `InstanceSyncResult`** — promoted from `Decodable` to `Codable` so the disk cache can round-trip them.

### Fixed

- **"Spinning wheel on site switch"** — caused by (a) fresh VMs created on every `activeSiteChanged()` losing prior in-memory state, and (b) `loadCachedThenFetch()` only rehydrating `summary` from disk (not `history` / `top`). Now covered by the per-site VM cache + expanded hydration above.
- **"Pull-to-refresh shows orange-exclamation error, then Try Again works"** — the Dashboard already kept cached data on refresh failure, but with no summary cached yet the initial refresh fell through to `.failed` → `ErrorView`. With the expanded hydration this only happens on a first-ever visit with zero prior state.
- **False "unreachable" banner on a single transient failure** — `fetchAll()` used to call `appState.probe(site:)` on the first failure of a streak, which fired two more requests against a possibly-flaky path and flipped `connectionStates[site]` to `.error` / `.offline` / etc. A one-off pull-to-refresh hiccup (DNS blip, transient timeout) therefore painted the unreachable banner until the next successful poll ~60–120s later. Now: (a) `consecutiveFailures` must reach ≥ 2 before we touch the connection state at all, (b) the error is categorized inline from the caught exception — no extra request — and (c) the Dashboard / Query Log banner visibility is gated on `vm.isSiteUnreachable` (the VM-local failure streak) rather than raw connection state, so a stale `.error` left behind by the initial probe can't flash the banner either. `isStale` is also only flipped to `true` on failure if the data is genuinely older than the stale threshold.
- **Banner flash on site switch** — if the cached VM for a site already had `consecutiveFailures >= 2` from a previous session, the banner would paint for one frame on site switch before the fresh fetch landed and cleared it. `DashboardViewModel.start()` now opens a 5-second "startup grace" window during which `isSiteUnreachable` reports false regardless of the failure count, and the UI shows cached data silently while the refresh is in flight. If the site is genuinely still down after the grace + another confirmed failure, the banner appears normally.

---

## [0.1.1] — 2026-04-19

### Added

- **Swipe between tabs on iPhone** — horizontal swipe on the main view switches between Dashboard / Query Log / Settings. Skipped on iPad where the sidebar already handles horizontal drags.

### Changed

- **Server version refresh** — `/api/health` is now re-fetched on every Dashboard poll cycle (and every pull-to-refresh) instead of only at startup, so Settings reflects the live server version after the server is upgraded without needing an app restart. Also keeps the cached connection state fresh.
- **User-script sandboxing enabled** (`ENABLE_USER_SCRIPT_SANDBOXING = YES`). The app has no custom Run Script phases, so this is a no-op flip that silences the Xcode recommendation and pre-empts a future Xcode default change.

---

## [0.1.0] — 2026-04-19

First externally-published release. Consolidates every feature, UX pass, and fix from the internal 0.0.6 iteration plus the 0.0.6 → 0.1.0 review cycle (iPad-native Dashboard, cleaner chart + filter UX, proper sync-time source, code review cleanup). A single tagged + published release kicks the GitHub Actions build workflow.

### Added

- **iPad-native Dashboard** (`IPadDashboardView`) — 4-wide stat row, stacked Query Activity bar chart + Query Types donut side-by-side at matched heights, 3-column Top Permitted / Top Blocked / Top Clients row, Pi-hole Instances last. Mirrors the MyPi web dashboard layout.
- **Sidebar tab style on iPad** via `.tabViewStyle(.sidebarAdaptable)` — Dashboard / Query Log / Settings live in a left sidebar; iPhone keeps the bottom tab bar unchanged.
- **Site switcher menu** in the `.principal` toolbar slot of Dashboard, Query Log, and Settings. Renders as plain bold text with a single site; becomes a menu with a chevron when more than one site is configured.
- **Query Log** — new pill-chip controls above the list for Filter (All / Permitted / Blocked / **Unique Clients**) and Time Range; info button opens a legend sheet explaining each status icon; `.searchable` domain / client search (server-side `?domain=` for queries; client-side filter in Unique Clients mode).
- **Unique Clients** view — when the Filter is set to Unique Clients the list switches to per-client rows (name, IP, total queries, blocked count, last seen) backed by the server's `/api/queries/clients` aggregate endpoint.
- **Per-site connection probing** — every configured site is probed with `/api/health` + `/api/stats/summary` on appear and on pull-to-refresh. Sites list shows a colored dot + connection-state label per row (Connected / Unauthorized / Offline / TLS error / Error / Unknown). Settings toolbar exposes a Manage Sites screen; SiteFormView has an explicit Delete Site button with a confirmation dialog.
- **Dedicated Connection section in Settings** — Site URL above Status (color-coded dot + label covering every state), Server Version from `/api/health`, negotiated TLS version (green for CA-validated, yellow + "Self-signed (pinned)" note for self-signed trust).
- **Shared `TimeRange` enum** mirroring the MyPi web dashboard: 15m, 1h, **Today**, 24h, 48h, 7d, 30d. Today is the default. Sub-hour / Today ranges use the server's `since=` ISO parameter so the window is wall-clock-aligned.
- **"Synced X ago"** indicator on each Pi-hole instance row, sourced from `/api/sync/status` (the hourly query-log sync) rather than the minute-by-minute stats poll. Per-instance failure turns the row red with "Sync failed X ago".
- **App icon** — shield-check matching the MyPi web favicon.

### Changed

- **Setup sheet** — blank Name now defaults to "Home" instead of blocking Save. Self-signed TOFU path runs `health()` once instead of twice.
- **Date parsing** — `APIClient` JSON decoder uses a custom `dateDecodingStrategy` trying four shapes (ISO8601 with/without fractional seconds, naive with/without). `HistoryBucket.timestamp`, `QueryEntry.timestamp`, `ClientSummary.lastSeen`, `InstanceSummary.lastSeenAt` are now `Date` / `Date?` decoded directly. Fixes the "2,025 yrs, 3 mths ago" relative-time bug from FastAPI's microsecond-precision timestamps.
- **Query Log refresh** no longer clears the list before fetching — keeps the List mounted during async fetch so the pull-to-refresh gesture stays attached and "Something went wrong" doesn't flash.
- **Query Log filter** — fixed a no-op: server takes `blocked=bool`, not `query_type=`.
- **Pi-hole instance status dot** — `status="online"` now renders green (was previously only `"enabled"`, so every real instance showed red).
- **Refresh cadence** — background `BGAppRefreshTask` plumbing removed. Dashboard polls every ~60s while in the foreground and refreshes on scene-phase `.active` (with a 5-second debounce against triple-firing).
- **Dashboard layout stability** — `StatCardView` pinned to `minHeight: 96` so cards stop resizing with value length; `QueryActivityChart` takes the selected `TimeRange` as an explicit x-axis domain so a single-bucket day (e.g. just after midnight) doesn't reshape the card.

### Fixed

- **URLSession leak** — `APIClient` now invalidates its session in `deinit`; previously every replaced site client leaked its `URLSession` + `TLSDelegate` pair because `URLSession` retains its delegate strongly until invalidated.
- **Dashboard poll retain cycle** — the poll `Task` now captures `self` weakly and the VM cancels it in `deinit`, so switching sites while Dashboard is visible no longer leaks the old VM + its polling task.
- **Foreground double-fetch** — `fetchAll()` guards against triggering within 5 seconds of the previous successful fetch, so scenePhase → poll-tick → tab-re-`onAppear` can't stack three overlapping fetch cycles.
- **Failure backoff** — after N consecutive failed fetches the poll interval doubles (capped at 16×) instead of hammering a down server at 4 req/min. Resets on first success. Also de-duped the per-failure site probe to only fire on the first failure of a streak.
- **Disk-cache leak on site delete** — `SiteStore.delete` now removes the cached summary / history / top files for the removed site.
- **Keychain fallback over-broad** — the `UserDefaults` fallback now only triggers on `errSecMissingEntitlement` (unsigned simulator builds) instead of any `SecItemAdd` failure.
- **Dead code removed** — unused `APIClient.blockedQueries`, `KeychainStore.certFingerprint(for:)` getter, `StatCardView.showsDisclosure`; legacy `SiteListView` that stood alone as a tab was deleted when Sites moved into Settings; `QueryHistoryChart` and `DNSQueriesOverTimeChart` collapsed into the shared `QueryActivityChart`.

### Security

- Review sweep confirmed zero telemetry / analytics SDKs, zero credential logging, TLS pinning cannot be bypassed from the UI, and the API key is only transmitted via the `X-API-Key` header.

---

## [0.0.5] — 2026-04-18

## [0.0.5] — 2026-04-18

### Fixed

- Query Log tab failed to load with "The data couldn't be read because it is missing." Root cause: `QueryPage` required a `pages` field in `init(from:)`, but the MyPi server's `/api/queries` endpoint never returns it — the server ships `{total, page, page_size, items}` only. `pages` is now computed from `total` and `pageSize` and removed from the decoded fields, so the decode succeeds against the real API shape.

---

## [0.0.4] — 2026-04-18

### Fixed

- Dashboard repeatedly failing with "Not authenticated" on iOS Simulator. Root cause: on an unsigned simulator build (as produced by `xcodebuild … CODE_SIGN_IDENTITY=""`) the Keychain rejects every `SecItemAdd` with `errSecMissingEntitlement`, so the API key saved at the end of the setup sheet never actually landed in the Keychain and subsequent authenticated requests went out with no `X-API-Key` header. The documented way to build for simulator is now ad-hoc signing (`CODE_SIGN_IDENTITY="-"`), which produces a signed binary the simulator Keychain accepts.

### Added

- `MyPi/MyPi.entitlements` with a `keychain-access-groups` entry, wired via `CODE_SIGN_ENTITLEMENTS` in `project.yml` so signed builds (simulator ad-hoc or future signed device builds via an Apple Developer Team) apply the correct entitlements.
- `KeychainStore` now transparently falls back to `UserDefaults` when `SecItemAdd` fails (e.g. fully unsigned builds). On properly signed builds the Keychain path succeeds and the fallback is never used — so there's no security regression on real device installs.

### Changed

- `.github/workflows/build.yml` — CI now builds with `CODE_SIGN_IDENTITY="-"` (ad-hoc) to match the recommended simulator build flags and to exercise the entitlements wiring.

---

## [0.0.3] — 2026-04-18

### Fixed

- Setup sheet now validates the API key before saving the site. Previously it only called the unauthenticated `/api/health` endpoint, so pasting a wrong/inactive key was silently accepted and the user only saw "Not authenticated" later when the dashboard tried to load. The sheet now also probes `/api/stats/summary` with the pasted key and surfaces `"API key rejected: <detail>"` inline if the server returns 401. Both the standard and self-signed/TOFU code paths perform the check.

### Added

- `APIClient.verifyAPIKey(_:)` — lightweight helper that probes an authenticated endpoint without having to persist the key to the Keychain first. Used by the setup sheet.

---

## [0.0.2] — 2026-04-18

### Fixed

- Cached API response types (`AggregatedSummary`, `HistoryResponse`, `TopStatsResponse` and their nested types) are now `Codable` so `DiskCache` can actually serialise them.
- `DiskCache.write(_:key:)` / `read(key:as:)` generic constraints raised to `Codable` to match `CachedResponse<T: Codable>`.
- `MyPiApp.handleBackgroundRefresh` now correctly invokes the static `scheduleBackgroundRefresh()` via `Self.`; removed the dead private free-function workaround at file scope.
- `DashboardView` stat card: replaced `LocalizedStringKey`-style `format:` interpolation (invalid in plain `String` context) with `Double.formatted(.number.precision(...))`.

### Changed

- Minimum deployment target raised from iOS 17 to iOS 18 to match the `Tab { }` API used by `ContentView`. Supported device set is unchanged (iPhone XS and later).

### Added

- `.github/workflows/build.yml` — CI workflow that builds the app for the iOS Simulator on push / pull request / release, and re-runs on every published release.

---

## [0.0.1] — 2026-04-14

### Added

- Initial project scaffold — all Swift source files, XcodeGen project spec, assets.
- **Multi-site model** — users can configure multiple MyPi server "sites" (e.g. home, office). Each site stores its base URL and API key in the Keychain.
- **Dashboard view** — stat cards (total queries, blocked, % blocked, domains on blocklist, cached, forwarded), per-instance systems table, query history chart (Swift Charts), top permitted/blocked domains, top clients.
- **Query log view** — paginated list with client, domain, status, and timestamp; filter by type (all / permitted / blocked / cached).
- **Onboarding sheet** — first-launch wizard for adding the first site (URL, API key, TLS options).
- **TLS security** — full validation by default; opt-in self-signed support with TOFU certificate pinning (SHA-256 fingerprint stored in Keychain).
- **Offline resilience** — disk cache of last successful response shown when network is unavailable; stale-data banner turns red after 2 missed poll cycles.
- **Network monitoring** — `NWPathMonitor` pauses polling when offline, resumes immediately on reconnect.
- **Background refresh** — `BGAppRefreshTask` keeps data reasonably fresh while app is backgrounded.
- **Settings** — per-site and global settings in an iOS Settings-style view (API key, hostname, TLS options, poll interval override).
- **Pushover notifications** — placeholder for future notification support (MVP uses server-side Pushover).
