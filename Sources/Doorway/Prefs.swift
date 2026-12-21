import AppKit
import Foundation

enum K {
    static let showIcon = "showIcon"
    static let showTitle = "showTitle"
    static let showTime = "showTime"
    static let showTimeLeft = "showTimeLeft"
    static let titleLimit = "titleLimit"
    static let hideBarWhenEmpty = "hideBarWhenEmpty"
    static let attendableOnlyBar = "attendableOnlyBar"
    static let showTomorrow = "showTomorrow"
    static let showTentative = "showTentative"
    static let showDeclined = "showDeclined"
    static let showAllDay = "showAllDay"
    static let showCanceled = "showCanceled"
    static let showNonVideo = "showNonVideo"
    static let preferNativeApps = "preferNativeApps"
    static let autoLaunch = "autoLaunch"
    static let autoLaunchMinutes = "autoLaunchMinutes"
    static let playSound = "playSound"
    static let soundName = "soundName"
    static let disabledCalendars = "disabledCalendars"
    static let disabledServices = "disabledServices"
    static let bookmarks = "bookmarks"
    static let launchedKeys = "launchedKeys"
    static let notify = "notify"
    static let notifyMinutes = "notifyMinutes"
    static let notifyAtStart = "notifyAtStart"
    static let browserBundle = "browserBundle"
    static let dndEnabled = "dndEnabled"
    static let dndMode = "dndMode"          // "joined" or "scheduled"
    static let dndGrace = "dndGrace"
    static let dndOnName = "dndOnName"
    static let dndOffName = "dndOffName"
    static let fullscreenAlert = "fullscreenAlert"
    static let fullscreenLead = "fullscreenLead"
    static let fullscreenOnlyVideo = "fullscreenOnlyVideo"
    static let hideTitles = "hideTitles"
    static let showSummary = "showSummary"
    static let hookEnabled = "hookEnabled"
    static let hookName = "hookName"
    static let customHosts = "customHosts"
    static let pausedUntil = "pausedUntil"
    static let skippedMeetings = "skippedMeetings"
}

enum LaunchStrategy: String { case app, browser }

enum Browsers {
    static let known: [(name: String, id: String)] = [
        ("Safari", "com.apple.Safari"), ("Google Chrome", "com.google.Chrome"), ("Microsoft Edge", "com.microsoft.edgemac"),
        ("Firefox", "org.mozilla.firefox"), ("Brave", "com.brave.Browser"), ("Arc", "company.thebrowser.Browser"),
    ]
    static var installed: [(name: String, id: String)] {
        known.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.id) != nil }
    }
}

enum Prefs {
    /// App or browser, per service. Google Meet defaults to the browser; everything else to its app.
    static func strategy(_ service: Service) -> LaunchStrategy {
        let raw = UserDefaults.standard.string(forKey: "strategy.\(service.rawValue)")
        return raw.flatMap(LaunchStrategy.init) ?? (service == .meet ? .browser : .app)
    }
    static func setStrategy(_ service: Service, _ value: LaunchStrategy) {
        UserDefaults.standard.set(value.rawValue, forKey: "strategy.\(service.rawValue)")
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            K.showIcon: true, K.showTitle: true, K.showTime: true, K.showTimeLeft: true,
            K.titleLimit: 30, K.hideBarWhenEmpty: false, K.attendableOnlyBar: false,
            K.showTomorrow: true, K.showTentative: true, K.showDeclined: false,
            K.showAllDay: false, K.showCanceled: false, K.showNonVideo: true,
            K.preferNativeApps: true, K.autoLaunch: false, K.autoLaunchMinutes: 1,
            K.playSound: true, K.notify: true, K.notifyMinutes: 3, K.notifyAtStart: true, K.browserBundle: "",
            K.dndEnabled: false, K.dndMode: "joined", K.dndGrace: 2,
            K.dndOnName: "Doorway Focus On", K.dndOffName: "Doorway Focus Off", K.soundName: "Glass", K.bookmarks: "[]",
            K.fullscreenAlert: false, K.fullscreenLead: 2, K.fullscreenOnlyVideo: true,
            K.hideTitles: false, K.showSummary: true, K.hookEnabled: false, K.hookName: "Doorway Joined", K.customHosts: "",
        ])
    }

    /// Hosts the user added for self-hosted meeting tools (Settings > Meetings > Custom meeting hosts).
    static var customHostList: [String] {
        (UserDefaults.standard.string(forKey: K.customHosts) ?? "")
            .components(separatedBy: CharacterSet(charactersIn: ", \n\t;"))
            .map { $0.lowercased().replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "") }
            .map { String($0.split(separator: "/").first ?? "") }
            .filter { !$0.isEmpty }
    }

    static func stringSet(_ key: String) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }
    static func setStringSet(_ key: String, _ value: Set<String>) {
        UserDefaults.standard.set(Array(value), forKey: key)
    }
}

/// Screen-share mode: replaces meeting titles with "Meeting" in the menu bar, menu, notifications and alerts.
enum Privacy {
    static var hideTitles: Bool { UserDefaults.standard.bool(forKey: K.hideTitles) }
    static func title(_ s: String) -> String { hideTitles ? "Meeting" : s }
}

struct Bookmark: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String = ""
    var url: String = ""

    static func decode(_ json: String) -> [Bookmark] {
        (try? JSONDecoder().decode([Bookmark].self, from: Data(json.utf8))) ?? []
    }
    static func encode(_ list: [Bookmark]) -> String {
        guard let data = try? JSONEncoder().encode(list) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}
