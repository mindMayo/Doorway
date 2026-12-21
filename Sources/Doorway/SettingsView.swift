import AppKit
import KeyboardShortcuts
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralTab().tabItem { Label("General", systemImage: "gearshape") }
            DisplayTab().tabItem { Label("Display", systemImage: "menubar.rectangle") }
            MeetingsTab().tabItem { Label("Meetings", systemImage: "video") }
            FocusTab().tabItem { Label("Focus", systemImage: "moon") }
            AlertsTab().tabItem { Label("Alerts", systemImage: "bell") }
            CalendarsTab().tabItem { Label("Calendars", systemImage: "calendar") }
            BookmarksTab().tabItem { Label("Bookmarks", systemImage: "bookmark") }
        }
        .frame(width: 560, height: 520)
    }
}

private struct GeneralTab: View {
    @EnvironmentObject var store: CalendarStore
    @State private var login = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Toggle("Launch Doorway at login", isOn: $login)
                .onChange(of: login) { _, on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                    catch { login = SMAppService.mainApp.status == .enabled }
                }
            Text("Login items work best when the app is in /Applications.")
                .font(.caption).foregroundStyle(.secondary)
            Section("Calendar access") {
                Text(store.authorized ? "Granted" : "Not granted")
                if !store.authorized { Button("Request access") { store.requestAccess() } }
            }
        }
        .formStyle(.grouped)
    }
}

private struct DisplayTab: View {
    @AppStorage(K.showIcon) private var showIcon = true
    @AppStorage(K.showTitle) private var showTitle = true
    @AppStorage(K.showTime) private var showTime = true
    @AppStorage(K.showTimeLeft) private var showTimeLeft = true
    @AppStorage(K.titleLimit) private var limit = 30
    @AppStorage(K.hideBarWhenEmpty) private var hideEmpty = false
    @AppStorage(K.attendableOnlyBar) private var attendableOnly = false
    @AppStorage(K.showTomorrow) private var showTomorrow = true
    @AppStorage(K.showTentative) private var showTentative = true
    @AppStorage(K.showDeclined) private var showDeclined = false
    @AppStorage(K.showAllDay) private var showAllDay = false
    @AppStorage(K.showCanceled) private var showCanceled = false
    @AppStorage(K.showSummary) private var showSummary = true
    @AppStorage(K.hideTitles) private var hideTitles = false

    var body: some View {
        Form {
            Section("Menu bar") {
                Toggle("Show icon", isOn: $showIcon)
                Toggle("Show next meeting", isOn: $showTitle)
                Toggle("Show time to next meeting", isOn: $showTime)
                Toggle("Show time left in current meeting", isOn: $showTimeLeft)
                Stepper("Limit title to \(limit) characters", value: $limit, in: 10...80, step: 5)
                Toggle("Hide message when there are no upcoming meetings", isOn: $hideEmpty)
                Toggle("Only accepted, tentative or own meetings in the bar", isOn: $attendableOnly)
            }
            Section("Menu") {
                Toggle("Show tomorrow's meetings", isOn: $showTomorrow)
                Toggle("Show tentative meetings", isOn: $showTentative)
                Toggle("Show declined meetings", isOn: $showDeclined)
                Toggle("Show all-day events", isOn: $showAllDay)
                Toggle("Show canceled meetings", isOn: $showCanceled)
                Toggle("Show day summary (meetings left, busy time, free after)", isOn: $showSummary)
            }
            Section("Screen sharing") {
                Toggle("Hide meeting titles", isOn: $hideTitles)
                KeyboardShortcuts.Recorder("Toggle hiding:", name: .toggleTitles)
                Text("Replaces titles with \"Meeting\" in the menu bar, the menu, notifications and the full-screen alert. Also available in the main menu.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct MeetingsTab: View {
    @EnvironmentObject var store: CalendarStore
    @AppStorage(K.showNonVideo) private var showNonVideo = true
    @AppStorage(K.browserBundle) private var browser = ""
    @AppStorage(K.autoLaunch) private var autoLaunch = false
    @AppStorage(K.autoLaunchMinutes) private var minutes = 1
    @AppStorage(K.playSound) private var playSound = true
    @AppStorage(K.soundName) private var soundName = "Glass"
    @AppStorage(K.customHosts) private var customHosts = ""
    @AppStorage(K.hookEnabled) private var hookEnabled = false
    @AppStorage(K.hookName) private var hookName = "Doorway Joined"
    private let sounds = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse", "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"]

    var body: some View {
        Form {
            Section("Services") {
                Toggle("Show events without a video link", isOn: $showNonVideo)
                ForEach(Service.allCases) { svc in
                    HStack {
                        Toggle(svc.name, isOn: Binding(
                            get: { !Prefs.stringSet(K.disabledServices).contains(svc.rawValue) },
                            set: { on in
                                var set = Prefs.stringSet(K.disabledServices)
                                if on { set.remove(svc.rawValue) } else { set.insert(svc.rawValue) }
                                Prefs.setStringSet(K.disabledServices, set)
                                store.reload()
                                store.objectWillChange.send()
                            }))
                        Picker("", selection: Binding(
                            get: { Prefs.strategy(svc) },
                            set: { Prefs.setStrategy(svc, $0); store.objectWillChange.send() })) {
                            Text("Open in app").tag(LaunchStrategy.app)
                            Text("Open in browser").tag(LaunchStrategy.browser)
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                }
                Picker("Browser for web links", selection: $browser) {
                    Text("System default").tag("")
                    ForEach(Browsers.installed, id: \.id) { Text($0.name).tag($0.id) }
                }
                Text("\"Open in app\" uses Zoom or Teams directly and falls back to the browser link. Choose a specific browser if your Google or Microsoft login lives there.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Custom meeting hosts") {
                TextField("Hosts, comma separated", text: $customHosts, prompt: Text("meet.example.com, video.company.de"))
                    .onChange(of: customHosts) { _, _ in store.reload() }
                Text("Links on these hosts count as meetings (listed above as \"Custom links\"). Useful for self-hosted Jitsi, BigBlueButton and similar tools.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Automation") {
                Toggle("Run a shortcut when I join a meeting", isOn: $hookEnabled)
                TextField("Shortcut name", text: $hookName).disabled(!hookEnabled)
                Button("Test shortcut") {
                    Hooks.meetingJoined(title: "Test meeting", url: URL(string: "https://example.com/test")!)
                }
                .disabled(!hookEnabled)
                Text("The shortcut gets the meeting title and link as text input (two lines). Use it for a Slack status, music, a timer and so on.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Auto-launch") {
                Toggle("Launch meetings automatically", isOn: $autoLaunch)
                Stepper("\(minutes) minute(s) before the start", value: $minutes, in: 0...15)
                    .disabled(!autoLaunch)
                Toggle("Play a sound first (launch about 3 seconds later)", isOn: $playSound)
                    .disabled(!autoLaunch)
                Picker("Sound", selection: $soundName) {
                    ForEach(sounds, id: \.self) { Text($0).tag($0) }
                }
                .disabled(!autoLaunch || !playSound)
                Text("Only meetings you organize or accepted are launched. Tentative and declined meetings never auto-launch.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct CalendarsTab: View {
    @EnvironmentObject var store: CalendarStore

    var body: some View {
        Form {
            Section("Show events from") {
                if store.calendars.isEmpty { Text("No calendars found. Check calendar access in the General tab.") }
                ForEach(store.calendars) { c in
                    Toggle(isOn: Binding(get: { store.isCalendarEnabled(c.id) },
                                         set: { store.setCalendar(c.id, enabled: $0) })) {
                        VStack(alignment: .leading) {
                            Text(c.title)
                            if !c.source.isEmpty { Text(c.source).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct BookmarksTab: View {
    @AppStorage(K.bookmarks) private var json = "[]"
    @State private var items: [Bookmark] = []

    var body: some View {
        VStack(alignment: .leading) {
            Text("Static meeting rooms or links that appear under Bookmarks in the menu.")
                .font(.caption).foregroundStyle(.secondary)
            List {
                ForEach($items) { $b in
                    HStack {
                        TextField("Name", text: $b.name).frame(width: 140)
                        TextField("URL", text: $b.url)
                        Button { items.removeAll { $0.id == b.id } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                    }
                }
            }
            Button("Add Bookmark") { items.append(Bookmark()) }
        }
        .padding()
        .onAppear { items = Bookmark.decode(json) }
        .onChange(of: items) { _, new in json = Bookmark.encode(new) }
    }
}

private struct AlertsTab: View {
    @EnvironmentObject var store: CalendarStore
    @AppStorage(K.fullscreenAlert) private var fullscreen = false
    @AppStorage(K.fullscreenLead) private var fullLead = 2
    @AppStorage(K.fullscreenOnlyVideo) private var fullVideo = true
    @AppStorage(K.notify) private var notify = true
    @AppStorage(K.notifyMinutes) private var minutes = 3
    @AppStorage(K.notifyAtStart) private var atStart = true

    var body: some View {
        Form {
            Section("Notifications") {
                Toggle("Notify me before meetings", isOn: $notify)
                Stepper("\(minutes) minute(s) before the start", value: $minutes, in: 1...30)
                    .disabled(!notify)
                Toggle("Second reminder when the meeting starts", isOn: $atStart)
                    .disabled(!notify)
                Text("Clicking a notification, or its Join button, joins the meeting. For a more visible reminder, set Doorway to Alerts instead of Banners in System Settings > Notifications.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Full-screen alert") {
                Toggle("Show a full-screen alert before meetings", isOn: $fullscreen)
                Stepper("\(fullLead) minute(s) before the start", value: $fullLead, in: 1...10)
                    .disabled(!fullscreen)
                Toggle("Only for meetings with a video link", isOn: $fullVideo)
                    .disabled(!fullscreen)
                Button("Test alert") { store.showTestAlert() }
                Text("Return joins, Esc dismisses, Snooze brings it back after a minute. Shown for meetings you organize, accepted or marked tentative. Pausing alerts from the menu also pauses this.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Global shortcut") {
                KeyboardShortcuts.Recorder("Join meeting:", name: .joinNext)
                Text("Joins the meeting that is running or starts within 15 minutes, otherwise the next one with a link.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct FocusTab: View {
    @EnvironmentObject var store: CalendarStore
    @AppStorage(K.dndEnabled) private var enabled = false
    @AppStorage(K.dndMode) private var mode = "joined"
    @AppStorage(K.dndGrace) private var grace = 2
    @AppStorage(K.dndOnName) private var onName = "Doorway Focus On"
    @AppStorage(K.dndOffName) private var offName = "Doorway Focus Off"

    var body: some View {
        Form {
            Section("Do Not Disturb during meetings") {
                Toggle("Turn Focus on while I'm in a meeting", isOn: $enabled)
                Picker("When", selection: $mode) {
                    Text("After I join through Doorway").tag("joined")
                    Text("During any accepted meeting with a link").tag("scheduled")
                }
                .disabled(!enabled)
                Stepper("Keep Focus \(grace) minute(s) after the scheduled end", value: $grace, in: 0...30)
                    .disabled(!enabled)
                Text("Focus turns off at the scheduled end plus the extra minutes, when you choose End Focus now in the menu, or when you quit Doorway. To still get Doorway's reminders during Focus, add Doorway under Allowed Notifications in that Focus.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Shortcuts (one-time setup)") {
                TextField("Shortcut that turns Focus on", text: $onName)
                TextField("Shortcut that turns Focus off", text: $offName)
                Text("macOS does not let apps switch Focus directly, so Doorway runs two shortcuts. In the Shortcuts app create one named exactly as above with the action Set Focus > Do Not Disturb > Turn On (until turned off), and one with Set Focus > Turn Off. Then use Test below.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Open Shortcuts") {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts") {
                            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                        }
                    }
                    Button("Test on") { store.focus.test(on: true) }
                    Button("Test off") { store.focus.test(on: false) }
                }
            }
        }
        .formStyle(.grouped)
    }
}
