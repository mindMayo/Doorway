import Foundation

/// Runs a user-defined Shortcut when a meeting is joined. The shortcut receives the meeting title and link
/// as two lines of text input, so it can set a Slack status, pause music, start a timer and so on.
enum Hooks {
    static func meetingJoined(title: String, url: URL) {
        let d = UserDefaults.standard
        guard d.bool(forKey: K.hookEnabled) else { return }
        let name = (d.string(forKey: K.hookName) ?? "").trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        DispatchQueue.global().async {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("doorway-\(UUID().uuidString).txt")
            try? "\(title)\n\(url.absoluteString)".write(to: file, atomically: true, encoding: .utf8)
            defer { try? FileManager.default.removeItem(at: file) }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["run", name, "--input-path", file.path]
            let err = Pipe()
            p.standardError = err
            p.standardOutput = Pipe()
            do { try p.run() } catch {
                Notifier.shared.post(title: "Shortcut failed", body: "\"\(name)\": \(error.localizedDescription)", url: nil, id: "hook-fail")
                return
            }
            p.waitUntilExit()
            if p.terminationStatus != 0 {
                let msg = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                Notifier.shared.post(title: "Join shortcut failed", body: "\"\(name)\": \(msg.isEmpty ? "see the Shortcuts app" : msg)", url: nil, id: "hook-fail")
            }
        }
    }
}
