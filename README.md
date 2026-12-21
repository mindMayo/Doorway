# Doorway

A personal menu bar meeting launcher for macOS 14 and later (in daily use on macOS 27).
Written from scratch in Swift/SwiftUI.

There are no prebuilt downloads: you build and sign Doorway yourself on your own Mac, which
takes about a minute.

## Build and run

Needs Xcode or the Command Line Tools (`xcode-select --install`).

    git clone https://github.com/mindMayo/Doorway.git
    cd Doorway
    ./build.sh install
    open /Applications/Doorway.app

`./build.sh` alone builds `build/Doorway.app` without installing it. First launch asks for
Calendar access (full access is required to read events).

No git? Use **Code → Download ZIP** on the GitHub page, unzip it, and run the same commands
from inside that folder.

## Updating

Doorway does not update itself. To get the latest version:

    cd Doorway
    git pull
    ./build.sh install

`build.sh install` quits the running Doorway and replaces the copy in /Applications. Your
settings are kept. With the ZIP download, download it again and rebuild the same way.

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

## Signing

`build.sh` signs the app on your own Mac, so there is no Apple Developer account involved
and Gatekeeper does not block it (it was never downloaded as an app).

By default the signature is ad-hoc, and macOS may then ask for Calendar and notification
access again after each rebuild. To avoid that, create a local certificate once:

    ./create-signing-cert.sh      # creates a local "Doorway Local" certificate
    ./build.sh install            # now signs with it automatically

## Not built

Automatic updates, prebuilt downloads and notarization (they need an Apple Developer account), Slack status (use the join shortcut for now), hooks for other events, Webex in-meeting control, MCP server.

## License

MIT, with one added restriction: the code may not be used to train or improve AI models (see `LICENSE`).

## Changelog

- **0.2.2**: published on GitHub with build, update and signing instructions; added a `LICENSE` (MIT, with an added clause excluding use of this code for AI training or ingestion, Anthropic named explicitly).
- **0.2.1**: macOS 27 (Golden Gate) audit and menu cleanup:
  - Fixed: two different "resume alerts" controls appeared at once while paused (the top banner's "Resume alerts" and a second "Resume now" inside the Pause alerts submenu). The submenu one is removed; the banner is now the single resume action.
  - Changed: `Preferences…` renamed to `Settings…` to match the naming macOS has used since Ventura.
  - Changed: the "Hide meeting titles" (screen sharing) toggle and its hotkey recorder moved from the Alerts tab to Display, next to the other menu-visibility settings, where it fits better.
  - Changed: `build.sh` now also accepts a ready-made `Resources/AppIcon.icns` when no `Resources/AppIcon.iconset` is present (the icon in this build was carried over unchanged from 0.2.0 this way).
  - **Known open item, not yet fixed in code:** macOS 27 hides non-symbol menu item images for apps linked against the macOS 27 SDK. After this build, check whether the video-camera icon next to meeting rows is still visible. If it is hidden, the fix is to stop relying on the icon alone (e.g. a text marker instead), not a settings change.
- **0.2.0**: full-screen alert, pause/skip, overlap marker, day summary, more services, join shortcut hook, screen-share mode.
- **0.1.0**: initial release.
