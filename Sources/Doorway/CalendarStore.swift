import AppKit
import Combine
import EventKit
import KeyboardShortcuts
import SwiftUI

struct CalendarInfo: Identifiable {
    let id: String
    let title: String
    let source: String
}

struct Meeting: Identifiable {
    let id: String
    let eventID: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let link: MeetingLink?
    let status: EKParticipantStatus
    let isOwn: Bool          // organized by me, or a personal event without attendees
    let isCanceled: Bool
    let calendarTitle: String

    init(_ ev: EKEvent) {
        let me = ev.attendees?.first(where: { $0.isCurrentUser })
        eventID = ev.eventIdentifier ?? ev.calendarItemIdentifier
        id = "\(eventID)|\(ev.startDate.timeIntervalSince1970)"
        title = (ev.title?.isEmpty == false) ? ev.title! : "(No title)"
        start = ev.startDate
        end = ev.endDate
        isAllDay = ev.isAllDay
        status = me?.participantStatus ?? .unknown
        isOwn = ev.organizer?.isCurrentUser ?? (ev.attendees == nil || ev.attendees?.isEmpty == true)
        isCanceled = ev.status == .canceled
        calendarTitle = ev.calendar.title
        link = MeetingLink.find(in: [ev.url?.absoluteString, ev.location, ev.structuredLocation?.title, ev.notes])
    }

    /// Placeholder meeting for the "Test alert" button.
    init(demoTitle: String, start: Date, link: MeetingLink?) {
        id = "demo|\(start.timeIntervalSince1970)"
        eventID = "demo"
        title = demoTitle
        self.start = start
        end = start.addingTimeInterval(1800)
        isAllDay = false
        self.link = link
        status = .accepted
        isOwn = true
        isCanceled = false
        calendarTitle = "Demo"
    }

    var isAttendable: Bool { isOwn || status == .accepted || status == .tentative }
}

@MainActor
final class CalendarStore: ObservableObject {
    @Published private(set) var meetings: [Meeting] = []
    @Published private(set) var calendars: [CalendarInfo] = []
    @Published private(set) var now = Date()
    @Published private(set) var authorized = false

    let focus = FocusController()
    private var focusForward: AnyCancellable?
    private let ek = EKEventStore()
    private var timer: Timer?
    private var tickCount = 0
    private var launched: Set<String> = Prefs.stringSet(K.launchedKeys)
    private var notified: Set<String> = []
    private var startNotified: Set<String> = []
    private var recentURLs: [String: Date] = [:]   // same room launched twice in a row is skipped
    @Published private(set) var pausedUntil: Date? = {
        let t = UserDefaults.standard.double(forKey: K.pausedUntil)
        return t > Date().timeIntervalSince1970 ? Date(timeIntervalSince1970: t) : nil
    }()
    @Published private var skipped: Set<String> = Prefs.stringSet(K.skippedMeetings)
    private var fullAlerted: Set<String> = []
    private var snoozeDue: [String: Date] = [:]

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: ek, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
        // Refresh after sleep, clock changes, midnight, and every time the menu is opened.
        let refresh: (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in self?.now = Date(); self?.reload() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: refresh)
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main, using: refresh)
        NotificationCenter.default.addObserver(forName: NSNotification.Name.NSSystemClockDidChange, object: nil, queue: .main, using: refresh)
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main, using: refresh)

        // Re-publish Focus changes so the menu and menu bar update.
        focusForward = focus.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        // Turn Focus off again when Doorway quits.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.focus.releaseSynchronously() }
        }
        Notifier.shared.onJoin = { [weak self] meetingID, url in
            Task { @MainActor in self?.joinFromNotification(meetingID: meetingID, url: url) }
        }

        KeyboardShortcuts.onKeyUp(for: .joinNext) { [weak self] in
            Task { @MainActor in self?.joinNext() }
        }
        KeyboardShortcuts.onKeyUp(for: .toggleTitles) {
            Task { @MainActor in
                let d = UserDefaults.standard
                d.set(!d.bool(forKey: K.hideTitles), forKey: K.hideTitles)
            }
        }

        refreshAuth()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    // MARK: Authorization

    func refreshAuth() {
        let status = EKEventStore.authorizationStatus(for: .event)
        authorized = (status == .fullAccess)
        if authorized { reload() } else if status == .notDetermined { requestAccess() }
    }

    func requestAccess() {
        Task {
            let ok = (try? await ek.requestFullAccessToEvents()) ?? false
            authorized = ok
            if ok { reload() }
        }
    }

    // MARK: Loading

    func reload() {
        guard authorized else { return }
        let all = ek.calendars(for: .event)
        calendars = all.map { CalendarInfo(id: $0.calendarIdentifier, title: $0.title, source: $0.source?.title ?? "") }
            .sorted { ($0.source, $0.title) < ($1.source, $1.title) }
        let disabled = Prefs.stringSet(K.disabledCalendars)
        let enabled = all.filter { !disabled.contains($0.calendarIdentifier) }
        guard !enabled.isEmpty else { meetings = []; return }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let end = cal.date(byAdding: .day, value: 2, to: start)!
        let predicate = ek.predicateForEvents(withStart: start, end: end, calendars: enabled)
        meetings = ek.events(matching: predicate).map(Meeting.init).sorted { $0.start < $1.start }
    }

    func isCalendarEnabled(_ id: String) -> Bool { !Prefs.stringSet(K.disabledCalendars).contains(id) }

    func setCalendar(_ id: String, enabled: Bool) {
        var set = Prefs.stringSet(K.disabledCalendars)
        if enabled { set.remove(id) } else { set.insert(id) }
        Prefs.setStringSet(K.disabledCalendars, set)
        reload()
        objectWillChange.send()
    }

    // MARK: Filtering

    private var visible: [Meeting] {
        let d = UserDefaults.standard
        return meetings.filter { m in
            if m.isCanceled && !d.bool(forKey: K.showCanceled) { return false }
            if m.status == .declined && !d.bool(forKey: K.showDeclined) { return false }
            if m.status == .tentative && !d.bool(forKey: K.showTentative) { return false }
            if m.isAllDay && !d.bool(forKey: K.showAllDay) { return false }
            if m.link == nil && !d.bool(forKey: K.showNonVideo) { return false }
            return true
        }
    }

    private var timed: [Meeting] { visible.filter { !$0.isAllDay } }

    var currentMeetings: [Meeting] { timed.filter { $0.start <= now && now < $0.end } }
    var currentMeeting: Meeting? { currentMeetings.first }

    func nextMeeting(forBar: Bool = false) -> Meeting? {
        var list = timed.filter { $0.start > now }
        if forBar && UserDefaults.standard.bool(forKey: K.attendableOnlyBar) {
            list = list.filter { $0.isAttendable && $0.status != .declined }
        }
        return list.first
    }

    var todayRemaining: [Meeting] {
        let cal = Calendar.current
        let current = Set(currentMeetings.map(\.id))
        return visible.filter { cal.isDateInToday($0.start) && !current.contains($0.id) && ($0.isAllDay || $0.start > now) }
    }
    var pastToday: [Meeting] {
        let cal = Calendar.current
        return timed.filter { cal.isDateInToday($0.start) && $0.end <= now }
    }
    var tomorrow: [Meeting] {
        let cal = Calendar.current
        return visible.filter { cal.isDateInTomorrow($0.start) }
    }

    // MARK: Actions

    /// Click = join (or open Calendar if there is no link). Shift-click = show in Calendar. Option-click = copy link.
    func activate(_ m: Meeting) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.shift) {
            reveal(m)
        } else if flags.contains(.option), let link = m.link {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(link.url.absoluteString, forType: .string)
        } else {
            open(m)
        }
    }

    func open(_ m: Meeting) {
        if let link = m.link { launch(link, title: m.title, end: m.end) } else { reveal(m) }
    }

    func joinFromNotification(meetingID: String?, url: String?) {
        if let meetingID, let m = meetings.first(where: { $0.id == meetingID }) {
            open(m)
        } else if let url, let u = URL(string: url) {
            NSWorkspace.shared.open(u)
        }
    }

    /// Opens a meeting link the way you configured per service (app or browser). Starts Focus if enabled.
    /// App strategy tries the native deep link, then the https link; failures raise a notification.
    func launch(_ link: MeetingLink, title: String, end: Date? = nil) {
        if let end { focus.engage(until: end) }
        Hooks.meetingJoined(title: title, url: link.url)
        let fallback = link.url
        func fail() {
            Notifier.shared.post(title: "Couldn't open meeting", body: "\(Privacy.title(title)). Click to try the link directly.", url: fallback, id: UUID().uuidString)
        }
        switch Prefs.strategy(link.service) {
        case .browser:
            openInBrowser(fallback, onFail: fail)
        case .app:
            let primary = link.appURL
            NSWorkspace.shared.open(primary, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                guard error != nil else { return }
                if primary != fallback {
                    NSWorkspace.shared.open(fallback, configuration: NSWorkspace.OpenConfiguration()) { _, err2 in
                        if err2 != nil { fail() }
                    }
                } else {
                    fail()
                }
            }
        }
    }

    /// Opens a URL in the chosen browser (Settings > Meetings), or the system default browser.
    private func openInBrowser(_ url: URL, onFail: @escaping () -> Void) {
        let ws = NSWorkspace.shared
        let chosen = UserDefaults.standard.string(forKey: K.browserBundle) ?? ""
        var appURL = chosen.isEmpty ? nil : ws.urlForApplication(withBundleIdentifier: chosen)
        if appURL == nil, let probe = URL(string: "https://example.com") { appURL = ws.urlForApplication(toOpen: probe) }
        guard let appURL else { onFail(); return }
        ws.open([url], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if error != nil { onFail() }
        }
    }

    func reveal(_ m: Meeting) {
        let id = m.eventID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? m.eventID
        if let url = URL(string: "ical://ekevent/\(id)?method=show&options=more") {
            NSWorkspace.shared.open(url)
        } else {
            revealInCalendar()
        }
    }

    func revealInCalendar() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Global hotkey: join the meeting that is running or starts within 15 minutes, otherwise the next one with a link.
    func joinNext() {
        reload()
        now = Date()
        let usable = timed.filter { $0.link != nil && !$0.isCanceled && $0.status != .declined }
        let near = usable.filter { $0.end > now && $0.start <= now.addingTimeInterval(900) }
        if let m = near.min(by: { abs($0.start.timeIntervalSince(now)) < abs($1.start.timeIntervalSince(now)) })
            ?? usable.first(where: { $0.start > now }) {
            open(m)
        } else {
            Notifier.shared.post(title: "No meeting to join", body: "Nothing with a link is coming up.", url: nil, id: "none")
        }
    }

    // MARK: Pause, skip, overlaps and day summary

    var isPaused: Bool { pausedUntil.map { $0 > Date() } ?? false }

    func pause(for interval: TimeInterval) { setPause(Date().addingTimeInterval(interval)) }

    func pauseUntilTomorrow() {
        let cal = Calendar.current
        setPause(cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date().addingTimeInterval(86400))
    }

    func resume() { setPause(nil) }

    private func setPause(_ date: Date?) {
        pausedUntil = date
        UserDefaults.standard.set(date?.timeIntervalSince1970 ?? 0, forKey: K.pausedUntil)
    }

    func isSkipped(_ m: Meeting) -> Bool { skipped.contains(m.id) }

    /// A skipped meeting gets no notification, full-screen alert or auto-launch.
    func toggleSkip(_ m: Meeting) {
        if skipped.contains(m.id) { skipped.remove(m.id) } else { skipped.insert(m.id) }
        Prefs.setStringSet(K.skippedMeetings, Set(skipped.suffix(300)))
    }

    func snooze(_ m: Meeting, minutes: Int) {
        snoozeDue[m.id] = Date().addingTimeInterval(TimeInterval(minutes * 60))
    }

    private var busy: [Meeting] { timed.filter { !$0.isCanceled && $0.status != .declined } }

    /// True if another meeting you attend overlaps this one in time.
    func overlaps(_ m: Meeting) -> Bool {
        guard !m.isAllDay, !m.isCanceled, m.isAttendable, m.status != .declined else { return false }
        return busy.contains { $0.id != m.id && $0.isAttendable && $0.start < m.end && m.start < $0.end }
    }

    /// One line for the menu: meetings left today, busy time (overlaps counted once) and when you are free.
    var daySummary: String? {
        let cal = Calendar.current
        let rest = busy.filter { $0.isAttendable && cal.isDateInToday($0.start) && $0.end > now }.sorted { $0.start < $1.start }
        guard let first = rest.first, let lastEnd = rest.map(\.end).max() else { return nil }
        var total: TimeInterval = 0
        var curStart = max(first.start, now)
        var curEnd = max(first.end, now)
        for m in rest.dropFirst() {
            let s = max(m.start, now)
            if s <= curEnd {
                curEnd = max(curEnd, m.end)
            } else {
                total += curEnd.timeIntervalSince(curStart)
                curStart = s
                curEnd = m.end
            }
        }
        total += curEnd.timeIntervalSince(curStart)
        return "\(rest.count) left today · \(MenuBarLabel.span(total)) busy · free after \(lastEnd.formatted(date: .omitted, time: .shortened))"
    }

    // MARK: Full-screen alert

    func showTestAlert() {
        let link = MeetingLink(service: .meet, url: URL(string: "https://meet.google.com/")!)
        AlertController.shared.show(Meeting(demoTitle: "Test meeting", start: Date().addingTimeInterval(90), link: link), store: self)
    }

    private func fullscreenAlerts() {
        let d = UserDefaults.standard
        guard authorized, !isPaused, d.bool(forKey: K.fullscreenAlert), !AlertController.shared.isShowing else { return }
        let lead = TimeInterval(max(1, d.integer(forKey: K.fullscreenLead)) * 60)
        let onlyVideo = d.bool(forKey: K.fullscreenOnlyVideo)
        for m in timed {
            guard !m.isCanceled, m.isAttendable, !skipped.contains(m.id), !launched.contains(m.id) else { continue }
            if onlyVideo && m.link == nil { continue }
            if let due = snoozeDue[m.id] {
                guard now >= due, m.end > now else { continue }
                snoozeDue[m.id] = nil
                AlertController.shared.show(m, store: self)
                return
            }
            guard !fullAlerted.contains(m.id) else { continue }
            let delta = m.start.timeIntervalSince(now)
            guard delta <= lead, delta >= -300 else { continue }   // not for meetings that started >5 min ago
            fullAlerted.insert(m.id)
            AlertController.shared.show(m, store: self)
            return
        }
    }

    // MARK: Ticking, notifications and auto-launch

    private func tick() {
        now = Date()
        tickCount += 1
        if tickCount % 20 == 0 { reload() }   // roughly every 5 minutes
        if let p = pausedUntil, p <= Date() { setPause(nil) }
        notifyUpcoming()
        fullscreenAlerts()
        autoLaunch()
        updateFocus()
    }

    /// "scheduled" mode: Focus whenever an accepted or own meeting with a link is running, even if joined elsewhere.
    private func updateFocus() {
        let d = UserDefaults.standard
        if d.bool(forKey: K.dndEnabled), d.string(forKey: K.dndMode) == "scheduled" {
            for m in currentMeetings where m.link != nil && !m.isCanceled && (m.isOwn || m.status == .accepted) {
                focus.engage(until: m.end)
            }
        }
        focus.check(now: now)
    }

    private func notifyUpcoming() {
        let d = UserDefaults.standard
        guard authorized, !isPaused, d.bool(forKey: K.notify) else { return }
        let lead = TimeInterval(max(1, d.integer(forKey: K.notifyMinutes)) * 60)
        let atStart = d.bool(forKey: K.notifyAtStart)
        for m in timed where !m.isCanceled && m.isAttendable && !skipped.contains(m.id) {
            let delta = m.start.timeIntervalSince(now)
            if !notified.contains(m.id), delta > 0, delta <= lead {
                notified.insert(m.id)
                let mins = Int((delta / 60).rounded(.up))
                let body = "Starts in \(mins) min" + (m.link.map { " · \($0.service.name)" } ?? "")
                Notifier.shared.post(title: Privacy.title(m.title), body: body, url: m.link?.url, id: m.id, meetingID: m.link == nil ? nil : m.id)
            }
            // "Starting now" nudge, unless you are already in it (auto-launched or joined).
            if atStart, !startNotified.contains(m.id), !launched.contains(m.id), delta <= 0, delta > -60 {
                startNotified.insert(m.id)
                Notifier.shared.post(title: Privacy.title(m.title), body: m.link == nil ? "Starting now" : "Starting now · tap to join",
                                     url: m.link?.url, id: m.id + "|start", meetingID: m.link == nil ? nil : m.id)
            }
        }
    }

    private func autoLaunch() {
        let d = UserDefaults.standard
        guard authorized, !isPaused, d.bool(forKey: K.autoLaunch) else { return }
        let lead = TimeInterval(max(0, d.integer(forKey: K.autoLaunchMinutes)) * 60)
        for m in timed {
            guard let link = m.link, !launched.contains(m.id), !m.isCanceled, !skipped.contains(m.id) else { continue }
            guard m.isOwn || m.status == .accepted else { continue }   // never tentative/declined
            let delta = m.start.timeIntervalSince(now)
            guard delta <= lead, delta >= -300 else { continue }       // not for meetings that started >5 min ago
            launched.insert(m.id)
            Prefs.setStringSet(K.launchedKeys, Set(launched.suffix(300)))
            // Skip if this exact room was launched in the last 15 minutes (back-to-back meetings in one room).
            let key = link.url.absoluteString
            if let last = recentURLs[key], now.timeIntervalSince(last) < 900 { continue }
            recentURLs[key] = now
            if d.bool(forKey: K.playSound), let sound = NSSound(named: d.string(forKey: K.soundName) ?? "Glass") {
                sound.play()
                let title = m.title
                let end = m.end
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.launch(link, title: title, end: end) }
            } else {
                launch(link, title: m.title, end: m.end)
            }
        }
    }
}
