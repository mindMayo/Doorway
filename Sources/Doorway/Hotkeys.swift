import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Joins the meeting that is running or about to start. Default: Control + Option + J.
    static let joinNext = Self("joinNext", default: .init(.j, modifiers: [.control, .option]))
    /// Toggles screen-share mode (hides meeting titles). No default; set it in Settings > Display.
    static let toggleTitles = Self("toggleTitles")
}
