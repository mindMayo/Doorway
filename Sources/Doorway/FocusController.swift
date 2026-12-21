import AppKit
import SwiftUI

/// Turns a macOS Focus (Do Not Disturb) on while you are in a meeting, by running two shortcuts from the
/// Shortcuts app. macOS has no public API for Focus, so you create the shortcuts once (see the Focus tab).
@MainActor
final class FocusController: ObservableObject {
    @Published private(set) var active = false
    @Published private(set) var until: Date?

    private var enabled: Bool { UserDefaults.standard.bool(forKey: K.dndEnabled) }
    private var onName: String { UserDefaults.standard.string(forKey: K.dndOnName) ?? "Doorway Focus On" }
    private var offName: String { UserDefaults.standard.string(forKey: K.dndOffName) ?? "Doorway Focus Off" }

    /// Start (or extend) Focus until the given meeting end plus the grace period.
    func engage(until end: Date) {
        guard enabled else { return }
        let grace = TimeInterval(max(0, UserDefaults.standard.integer(forKey: K.dndGrace)) * 60)
        let target = end.addingTimeInterval(grace)
        until = max(until ?? target, target)
        guard !active else { return }
        active = true
        run(onName, turningOn: true)
    }

    func release() {
        guard active else { return }
        active = false
        until = nil
        run(offName, turningOn: false)
    }

    func check(now: Date) {
        guard active else { return }
        if !enabled { release(); return }
        if let until, now > until { release() }
    }

    func releaseSynchronously() {
        guard active else { return }
        active = false
        until = nil
        _ = Self.runBlocking(offName)
    }

    func test(on: Bool) {
        run(on ? onName : offName, turningOn: false, announce: true)
    }

    private func run(_ name: String, turningOn: Bool, announce: Bool = false) {
        Self.runShortcut(name) { ok, message in
            if ok {
                if announce { Notifier.shared.post(title: "Shortcut ran", body: "\"\(name)\" worked.", url: nil, id: "focus-ok") }
                return
            }
            let detail = message.isEmpty ? "Create it in the Shortcuts app (Doorway > Focus tab explains how)." : message
            Notifier.shared.post(title: "Focus shortcut failed", body: "\"\(name)\": \(detail)", url: nil, id: "focus-fail")
            if turningOn { Task { @MainActor in self.active = false; self.until = nil } }
        }
    }

    nonisolated static func runBlocking(_ name: String) -> (Bool, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = ["run", name]
        let err = Pipe()
        p.standardError = err
        p.standardOutput = Pipe()
        do { try p.run() } catch { return (false, error.localizedDescription) }
        p.waitUntilExit()
        let msg = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return (p.terminationStatus == 0, msg.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    nonisolated static func runShortcut(_ name: String, completion: @escaping (Bool, String) -> Void) {
        DispatchQueue.global().async {
            let r = runBlocking(name)
            completion(r.0, r.1)
        }
    }
}
