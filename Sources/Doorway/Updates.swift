import Sparkle

/// Wraps Sparkle's standard updater. Started once at launch (see App.swift); checks run on the
/// SUScheduledCheckInterval from Info.plist, and "Check for Updates…" in the menu triggers one on demand.
@MainActor
final class UpdateController {
    static let shared = UpdateController()

    private let controller: SPUStandardUpdaterController

    private init() {
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }
}
