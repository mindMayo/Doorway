import AppKit
import UserNotifications

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    /// Called on the main thread when the user clicks a notification or its Join button (meetingID, fallback URL).
    var onJoin: ((String?, String?) -> Void)?

    func setup() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let join = UNNotificationAction(identifier: "JOIN", title: "Join", options: [.foreground])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "MEETING", actions: [join], intentIdentifiers: [], options: [])
        ])
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func post(title: String, body: String, url: URL?, id: String, meetingID: String? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        var info: [String: String] = [:]
        if let url { info["url"] = url.absoluteString }
        if let meetingID { info["meetingID"] = meetingID }
        content.userInfo = info
        if url != nil || meetingID != nil { content.categoryIdentifier = "MEETING" }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        if action == UNNotificationDefaultActionIdentifier || action == "JOIN" {
            let info = response.notification.request.content.userInfo
            let mid = info["meetingID"] as? String
            let url = info["url"] as? String
            DispatchQueue.main.async {
                if let cb = self.onJoin { cb(mid, url) }
                else if let url, let u = URL(string: url) { NSWorkspace.shared.open(u) }
            }
        }
        completionHandler()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
