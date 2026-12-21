import AppKit
import SwiftUI

struct MenuContent: View {
    @EnvironmentObject var store: CalendarStore
    @Environment(\.openSettings) private var openSettings
    @AppStorage(K.showTomorrow) private var showTomorrow = true
    @AppStorage(K.bookmarks) private var bookmarksJSON = "[]"
    @AppStorage(K.hideTitles) private var hideTitles = false
    @AppStorage(K.showSummary) private var showSummary = true

    var body: some View {
        if store.focus.active {
            Section("Focus is on") {
                if let until = store.focus.until { Text("Until \(until.formatted(date: .omitted, time: .shortened))") }
                Button("End Focus now") { store.focus.release() }
            }
        }

        if store.isPaused, let until = store.pausedUntil {
            Section("Alerts paused") {
                Text("Until " + (Calendar.current.isDateInToday(until)
                                 ? until.formatted(date: .omitted, time: .shortened)
                                 : until.formatted(.dateTime.weekday(.abbreviated).hour().minute())))
                Button("Resume alerts") { store.resume() }
            }
        }

        if !store.authorized {
            Text("Doorway needs calendar access")
            Button("Grant Access…") { store.requestAccess() }
            Button("Open Privacy Settings…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                    NSWorkspace.shared.open(url)
                }
            }
        } else {
            meetingSections
        }

        let bookmarks = Bookmark.decode(bookmarksJSON).filter { URL(string: $0.url) != nil && !$0.url.isEmpty }
        if !bookmarks.isEmpty {
            Divider()
            Menu("Bookmarks") {
                ForEach(bookmarks) { b in
                    Button(b.name.isEmpty ? b.url : b.name) {
                        if let url = URL(string: b.url) { NSWorkspace.shared.open(url) }
                    }
                }
            }
        }

        Divider()
        Menu("Pause alerts") {
            Button("For 1 hour") { store.pause(for: 3600) }
            Button("Until tomorrow") { store.pauseUntilTomorrow() }
        }
        Toggle("Hide meeting titles (screen sharing)", isOn: $hideTitles)
        Divider()
        Button("Open Calendar") { store.revealInCalendar() }
        Text("⌥ click copies link · ⇧ click shows in Calendar · ⚠︎ overlaps").font(.caption)
        Button("Check for Updates…") { UpdateController.shared.checkForUpdates() }
        Button("Settings…") {
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        .keyboardShortcut(",")
        Button("Quit Doorway") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    @ViewBuilder private var meetingSections: some View {
        if showSummary, let summary = store.daySummary { Text(summary).font(.caption) }

        if let next = store.nextMeeting() {
            Section("Next Meeting") {
                row(next, withDay: true)
                Button(store.isSkipped(next) ? "Alerts skipped (undo)" : "Skip alerts for this meeting") { store.toggleSkip(next) }
            }
        } else {
            Text("No upcoming meetings")
        }

        if !store.currentMeetings.isEmpty {
            Section("Active Meetings") {
                ForEach(store.currentMeetings) { row($0) }
            }
        }

        Section("Today's Meetings") {
            if store.todayRemaining.isEmpty {
                Text("Done for today! 🎉")
            } else {
                ForEach(store.todayRemaining) { row($0) }
            }
        }

        if showTomorrow, !store.tomorrow.isEmpty {
            Section("Tomorrow") { ForEach(store.tomorrow) { row($0) } }
        }

        if !store.pastToday.isEmpty {
            Menu("Past Meetings") { ForEach(store.pastToday.reversed()) { row($0) } }
        }
    }

    private func row(_ m: Meeting, withDay: Bool = false) -> some View {
        var when = m.isAllDay ? "All day" : m.start.formatted(date: .omitted, time: .shortened)
        if withDay && !Calendar.current.isDateInToday(m.start) {
            when = m.start.formatted(.dateTime.weekday(.abbreviated)) + " " + when
        }
        let title = hideTitles ? "Meeting" : m.title
        let flag = store.overlaps(m) ? "  ⚠︎" : ""
        return Button {
            store.activate(m)
        } label: {
            if m.link != nil {
                Label("\(when)  \(title)\(flag)", systemImage: "video.fill")
            } else {
                Text("\(when)  \(title)\(flag)")
            }
        }
    }
}
