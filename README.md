# Doorway

A personal menu bar meeting launcher for current macOS (14+, built for macOS 27, not yet tested).
Written from scratch in Swift/SwiftUI.

## Build and run

Needs Xcode or the Command Line Tools (`xcode-select --install`).

    cd ~/Downloads/Doorway
    ./build.sh            # builds build/Doorway.app (ad-hoc signed)
    ./build.sh install    # also copies it to /Applications
    open /Applications/Doorway.app

First launch asks for Calendar access (full access is required to read events).

## Features

- Menu bar: next meeting with countdown, or time left in the current meeting
- Menu: next, active, today, tomorrow, past meetings, bookmarks. Click joins; Option-click copies the link; Shift-click shows the event in Calendar. Only events with a link show the video icon.
- Link detection (event URL, then location, then notes): Zoom, Teams, Google Meet, Webex, FaceTime, GoTo, BlueJeans, Discord, Slack Huddle, Jitsi Meet, Whereby, plus your own self-hosted hosts. Unwraps Outlook Safe Links and Google redirects, ignores recordings and dial-in pages. Patterns are in `MeetingLink.swift`.
- Joining: per service, open in the app or in a browser of your choice. Zoom and Teams use native deep links with automatic fallback. A notification appears if a link cannot be opened.
- Auto-launch N minutes before the start, with optional sound (own or accepted meetings only; the same room is not launched twice within 15 minutes)
- Reminder a few minutes before each meeting and a second one at the start; notifications have a Join button
- Optional full-screen alert before a meeting (Return joins, Esc dismisses, Snooze, skip this meeting), on all screens
- Pause alerts for an hour or until tomorrow (also pauses auto-launch); skip alerts for a single meeting
- Screen-share mode: hides meeting titles in the bar, menu, notifications and alerts (menu toggle or own hotkey)
- Overlap marker (⚠︎) and a day summary line (meetings left, busy time, free after)
- Run a Shortcut when you join a meeting (gets title and link as input)
- Focus (Do Not Disturb) while you are in a meeting, via two shortcuts you create once in the Shortcuts app (see the Focus tab)
- Global hotkey (default Control+Option+J) to join the running or next meeting
- Refreshes on menu open, after sleep, at midnight and on clock changes
- Calendar selection, show/hide tentative, declined, all-day, canceled, non-video events; launch at login; bookmarks

## Stable permissions (recommended, once)

Ad-hoc signed apps can be asked for Calendar and notification access again after a rebuild.

    ./create-signing-cert.sh      # creates a local "Doorway Local" certificate
    ./build.sh install            # now signs with it automatically

## Auto-updates

Doorway checks `mindMayo/doorway`'s latest GitHub Release once a day (and on "Check for
Updates…" in the menu), via [Sparkle](https://sparkle-project.org). Every push to `main`
builds, signs and publishes a new release automatically — see
`.github/workflows/release.yml`.

**One-time setup**, after your first `swift build` has resolved the Sparkle package:

1. Generate a signing keypair (stored in this Mac's keychain, plus printed to the terminal):

       .build/artifacts/sparkle/Sparkle/bin/generate_keys

2. In the repo on GitHub, add two **Settings → Secrets and variables → Actions** secrets:
   - `SPARKLE_PUBLIC_KEY` — the public key the command above printed
   - `SPARKLE_PRIVATE_KEY` — export it with `generate_keys -x -` and paste that output

   The private key never needs to touch this repo, your Mac's disk (beyond the keychain), or
   Claude — it goes straight into the GitHub secret.
3. Push to `main`. The Action fills `SUPublicEDKey` into `Info.plist` at build time from the
   `SPARKLE_PUBLIC_KEY` secret, so you don't commit it by hand.

**Important limitation:** this repo builds and signs the app ad-hoc (no Apple Developer ID,
no notarization — same as local `./build.sh`). Gatekeeper will likely still flag an
auto-downloaded update as "unverified" the first time you open it after each update, needing
a one-time right-click → Open (or System Settings → Privacy & Security → Open Anyway). Real
one-click frictionless updates need an Apple Developer Program membership ($99/year) and
notarizing the build in CI (`notarytool`) — ask if you want that wired in later.

## Not built

Slack status (use the join shortcut for now), hooks for other events, Webex in-meeting control, MCP server, notarization.

## Changelog

- **0.2.2** — auto-updates via Sparkle, wired to GitHub Releases built on every push to `main`; added a `LICENSE` (MIT, with an added clause excluding use of this code for AI training/ingestion, Anthropic named explicitly).
- **0.2.1** — macOS 27 (Golden Gate) audit and menu cleanup:
  - Fixed: two different "resume alerts" controls appeared at once while paused (the top banner's "Resume alerts" and a second "Resume now" inside the Pause alerts submenu). The submenu one is removed; the banner is now the single resume action.
  - Changed: `Preferences…` renamed to `Settings…` to match the naming macOS has used since Ventura.
  - Changed: the "Hide meeting titles" (screen sharing) toggle and its hotkey recorder moved from the Alerts tab to Display, next to the other menu-visibility settings, where it fits better.
  - Changed: `build.sh` now also accepts a ready-made `Resources/AppIcon.icns` when no `Resources/AppIcon.iconset` is present (the icon in this build was carried over unchanged from 0.2.0 this way).
  - **Known open item, not yet fixed in code:** macOS 27 hides non-symbol menu item images for apps linked against the macOS 27 SDK. After this build, check whether the video-camera icon next to meeting rows is still visible. If it is hidden, the fix is to stop relying on the icon alone (e.g. a text marker instead), not a settings change.
- **0.2.0** — full-screen alert, pause/skip, overlap marker, day summary, more services, join shortcut hook, screen-share mode.
- **0.1.0** — initial release.
