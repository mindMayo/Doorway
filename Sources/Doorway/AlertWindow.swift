import AppKit
import SwiftUI

/// Borderless windows cannot become key by default; the alert needs it for Return and Esc.
private final class AlertWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Shows the full-screen "meeting starts soon" alert on every screen.
@MainActor
final class AlertController {
    static let shared = AlertController()
    private var windows: [NSWindow] = []
    var isShowing: Bool { !windows.isEmpty }

    func show(_ m: Meeting, store: CalendarStore) {
        guard !isShowing else { return }
        let d = UserDefaults.standard
        if d.bool(forKey: K.playSound), let sound = NSSound(named: d.string(forKey: K.soundName) ?? "Glass") { sound.play() }

        let view = AlertView(
            meeting: m,
            onJoin: { [weak self] in self?.close(); store.open(m) },
            onSnooze: { [weak self] in self?.close(); store.snooze(m, minutes: 1) },
            onDismiss: { [weak self] in self?.close() },
            onSkip: { [weak self] in self?.close(); store.toggleSkip(m) }
        )
        for screen in NSScreen.screens {
            let w = AlertWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: view)
            w.setFrame(screen.frame, display: true)
            w.orderFrontRegardless()
            windows.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
    }

    func close() {
        let old = windows
        windows = []
        old.forEach { $0.orderOut(nil) }
        // Keep the windows alive until the button action that closed them has returned.
        DispatchQueue.main.async { withExtendedLifetime(old) {} }
    }
}

struct AlertView: View {
    let meeting: Meeting
    let onJoin: () -> Void
    let onSnooze: () -> Void
    let onDismiss: () -> Void
    let onSkip: () -> Void

    private var subtitle: String {
        var parts = [meeting.start.formatted(date: .omitted, time: .shortened)]
        if let link = meeting.link { parts.append(link.service.name) }
        return parts.joined(separator: " · ")
    }

    private func countdown(now: Date) -> String {
        let t = meeting.start.timeIntervalSince(now)
        if t <= 0 { return "Starting now" }
        let s = Int(t.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.88).ignoresSafeArea()
            VStack(spacing: 18) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(countdown(now: ctx.date))
                        .font(.system(size: 64, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                Text(Privacy.title(meeting.title))
                    .font(.system(size: 32, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.7))
                HStack(spacing: 14) {
                    if meeting.link != nil {
                        Button("Join") { onJoin() }
                            .keyboardShortcut(.defaultAction)
                            .buttonStyle(.borderedProminent)
                    }
                    Button("Snooze 1 min") { onSnooze() }
                    Button("Dismiss") { onDismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                .controlSize(.extraLarge)
                .padding(.top, 8)
                Button("Don't alert me for this meeting") { onSkip() }
                    .buttonStyle(.link)
                Text("Return joins · Esc dismisses")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(40)
            .frame(maxWidth: 720)
        }
        .environment(\.colorScheme, .dark)
    }
}
