import AppKit
import SwiftUI

struct MenuBarLabel: View {
    @EnvironmentObject var store: CalendarStore
    @AppStorage(K.showIcon) private var showIcon = true
    @AppStorage(K.showTitle) private var showTitle = true
    @AppStorage(K.showTime) private var showTime = true
    @AppStorage(K.showTimeLeft) private var showTimeLeft = true
    @AppStorage(K.titleLimit) private var limit = 30
    @AppStorage(K.hideBarWhenEmpty) private var hideWhenEmpty = false
    @AppStorage(K.attendableOnlyBar) private var attendableOnly = false
    @AppStorage(K.hideTitles) private var hideTitles = false

    /// Doorway glyph for the menu bar (template image: adapts to light/dark mode automatically).
    private static let glyph: NSImage = {
        let image = NSImage(named: "MenuBarIcon") ?? NSImage(systemSymbolName: "video.fill", accessibilityDescription: nil) ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()

    var body: some View {
        let text = barText
        HStack(spacing: 4) {
            if store.focus.active { Image(systemName: "moon.fill") }
            if store.isPaused { Image(systemName: "bell.slash.fill") }
            if showIcon || text.isEmpty { Image(nsImage: Self.glyph) }
            if !text.isEmpty { Text(text) }
        }
    }

    private var barText: String {
        guard showTitle, store.authorized else { return "" }
        let now = store.now
        let next = store.nextMeeting(forBar: true)
        if showTimeLeft, let cur = store.currentMeeting,
           next.map({ $0.start.timeIntervalSince(now) > 600 }) ?? true {
            return clip(cur.title) + " · " + Self.span(cur.end.timeIntervalSince(now)) + " left"
        }
        guard let n = next else { return hideWhenEmpty ? "" : "No upcoming meetings" }
        let delta = n.start.timeIntervalSince(now)
        guard showTime else { return clip(n.title) }
        if delta <= 60 { return clip(n.title) + " · now" }
        if delta < 8 * 3600 { return clip(n.title) + " · in " + Self.span(delta) }
        return clip(n.title) + " · " + n.start.formatted(date: .omitted, time: .shortened)
    }

    private func clip(_ raw: String) -> String {
        let s = hideTitles ? "Meeting" : raw
        let n = max(8, limit)
        return s.count > n ? String(s.prefix(n - 1)) + "…" : s
    }

    static func span(_ t: TimeInterval) -> String {
        let minutes = max(0, Int((t / 60).rounded(.up)))
        if minutes < 60 { return "\(minutes)m" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}
