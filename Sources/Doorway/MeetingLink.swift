import Foundation

// All provider URL patterns live in `Service.matches`. If a provider changes its link format, edit it here.
enum Service: String, CaseIterable, Identifiable {
    case zoom, teams, meet, webex, facetime, gotomeeting, bluejeans, discord, slack, jitsi, whereby, custom
    var id: String { rawValue }

    var name: String {
        switch self {
        case .zoom: return "Zoom"
        case .teams: return "Microsoft Teams"
        case .meet: return "Google Meet"
        case .webex: return "Webex"
        case .facetime: return "FaceTime"
        case .gotomeeting: return "GoTo Meeting"
        case .bluejeans: return "BlueJeans"
        case .discord: return "Discord"
        case .slack: return "Slack Huddle"
        case .jitsi: return "Jitsi Meet"
        case .whereby: return "Whereby"
        case .custom: return "Custom links"
        }
    }

    func matches(_ url: URL) -> Bool {
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased()
        let query = (url.query ?? "").lowercased()
        func hostIs(_ d: String) -> Bool { host == d || host.hasSuffix("." + d) }
        // Never treat recordings, dial-in pages or options pages as joinable meetings.
        if path.contains("/rec/") || path.contains("recording") || path.contains("dialin") || path.contains("meetingoptions") {
            return false
        }
        switch self {
        case .zoom:
            return (hostIs("zoom.us") || hostIs("zoom.com") || hostIs("zoomgov.com"))
                && ["/j/", "/my/", "/s/", "/w/", "/wc/join/"].contains { path.hasPrefix($0) }
        case .teams:
            return (host == "teams.microsoft.com" && (path.contains("/l/meetup-join") || path.contains("/meet/")))
                || (host == "teams.live.com" && path.contains("/meet/"))
                || (host == "teams.microsoft.us" && path.contains("/l/meetup-join"))
        case .meet:
            return host == "meet.google.com"
                && (path.range(of: #"^/[a-z]{3}-[a-z]{4}-[a-z]{3}"#, options: .regularExpression) != nil || path.hasPrefix("/lookup/"))
        case .webex:
            return hostIs("webex.com")
                && (path.contains("/meet/") || path.contains("/join") || query.contains("mtid") || path.contains("/wbxmjs/joinservice") || path.contains("/webappng/"))
        case .facetime:
            return host == "facetime.apple.com" && path.hasPrefix("/join")
        case .gotomeeting:
            return host == "gotomeet.me" || ((hostIs("gotomeeting.com") || hostIs("goto.com")) && (path.contains("/join/") || path.contains("/meeting/")))
        case .bluejeans:
            return hostIs("bluejeans.com") && path.count > 1
        case .discord:
            return host == "discord.gg" || (hostIs("discord.com") && path.hasPrefix("/channels/"))
        case .slack:
            return hostIs("slack.com") && path.contains("/huddle/")
        case .jitsi:
            return host == "meet.jit.si" && path.count > 1
        case .whereby:
            return hostIs("whereby.com") && path.count > 1
        case .custom:
            return path.count > 1 && Prefs.customHostList.contains { hostIs($0) }
        }
    }
}

struct MeetingLink {
    let service: Service
    let url: URL

    /// Sources are checked in priority order (event URL, location, notes); the first source with a match wins,
    /// and within a source the first matching link wins.
    static func find(in sources: [String?]) -> MeetingLink? {
        let disabled = Prefs.stringSet(K.disabledServices)
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        for text in sources.compactMap({ $0 }) where !text.isEmpty {
            let cleaned = text
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&#43;", with: "+")
            let range = NSRange(cleaned.startIndex..., in: cleaned)
            let found = detector?.matches(in: cleaned, options: [], range: range).compactMap { $0.url } ?? []
            for raw in found {
                let url = unwrap(raw)
                for service in Service.allCases where !disabled.contains(service.rawValue) && service.matches(url) {
                    return MeetingLink(service: service, url: url)
                }
            }
        }
        return nil
    }

    /// Unwraps tracking and security wrappers (Outlook Safe Links, Google redirects).
    static func unwrap(_ url: URL, depth: Int = 0) -> URL {
        guard depth < 4, let host = url.host?.lowercased() else { return url }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func target(_ names: [String]) -> URL? {
            for n in names {
                if let v = items.first(where: { $0.name == n })?.value, let u = URL(string: v), u.scheme?.hasPrefix("http") == true { return u }
            }
            return nil
        }
        if host.hasSuffix("safelinks.protection.outlook.com"), let u = target(["url"]) { return unwrap(u, depth: depth + 1) }
        if (host == "www.google.com" || host == "google.com"), url.path == "/url", let u = target(["q", "url"]) { return unwrap(u, depth: depth + 1) }
        return url
    }

    /// Native deep link for the service's app (Zoom, Teams). Other services use the https link,
    /// which macOS routes to the installed app. See CalendarStore.launch for the fallback logic.
    var appURL: URL {
        switch service {
        case .zoom:
            let parts = url.path.split(separator: "/")
            if parts.count >= 2, parts[0] == "j" {
                var comps = URLComponents()
                comps.scheme = "zoommtg"
                comps.host = url.host
                comps.path = "/join"
                var items = [URLQueryItem(name: "action", value: "join"), URLQueryItem(name: "confno", value: String(parts[1]))]
                if let pwd = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "pwd" })?.value {
                    items.append(URLQueryItem(name: "pwd", value: pwd))
                }
                comps.queryItems = items
                return comps.url ?? url
            }
            return url
        case .teams:
            var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            comps?.scheme = "msteams"
            return comps?.url ?? url
        default:
            return url
        }
    }
}
