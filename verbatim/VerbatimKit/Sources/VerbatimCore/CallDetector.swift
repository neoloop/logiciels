import Foundation

/// Décide quand un appel commence et se termine, d'après les apps qui utilisent le micro.
public struct CallDetector: Sendable {
    public enum Event: Equatable, Sendable { case started(String), ended(String) }

    static let apps: [(prefix: String, name: String)] = [
        ("us.zoom.", "Zoom"),
        ("com.microsoft.teams", "Microsoft Teams"),
        ("com.cisco.webex", "Webex"),
        ("cisco-systems.spark", "Webex"),
        ("com.webex.", "Webex"),
        ("com.tinyspeck.slackmacgap", "Slack"),
        ("net.whatsapp.", "WhatsApp"),
        ("com.apple.facetime", "FaceTime"),
        ("com.google.chrome", "Chrome"),
        ("com.apple.webkit", "Safari"),
        ("com.apple.safari", "Safari"),
        ("com.microsoft.edgemac", "Edge"),
        ("org.mozilla.firefox", "Firefox"),
        ("company.thebrowser.", "Arc"),
    ]

    public static func appName(_ bundleID: String) -> String? {
        let id = bundleID.lowercased()
        return apps.first { id.hasPrefix($0.prefix) }?.name
    }

    public private(set) var current: String?
    private var candidate: String?
    private var streak = 0
    private var silence = 0

    public init() {}

    /// À appeler à chaque relevé. Deux relevés pour démarrer, trois pour arrêter :
    /// une app qui teste le micro ou change de périphérique ne déclenche rien.
    public mutating func update(bundleIDsUsingMic ids: [String]) -> Event? {
        let active = ids.compactMap(Self.appName)
        if let app = current {
            silence = active.contains(app) ? 0 : silence + 1
            guard silence >= 3 else { return nil }
            current = nil; candidate = nil; streak = 0; silence = 0
            return .ended(app)
        }
        guard let app = active.first else { candidate = nil; streak = 0; return nil }
        streak = app == candidate ? streak + 1 : 1
        candidate = app
        guard streak >= 2 else { return nil }
        current = app; silence = 0
        return .started(app)
    }
}
