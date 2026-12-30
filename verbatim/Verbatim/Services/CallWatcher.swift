#if os(macOS)
import UserNotifications
import VerbatimCore

/// Surveille le début et la fin des appels sur Mac.
@MainActor
final class CallWatcher: NSObject, UNUserNotificationCenterDelegate {
    private let model: AppModel
    private var detector = CallDetector()
    private var loop: Task<Void, Never>?

    init(model: AppModel) { self.model = model }

    func start() {
        guard loop == nil else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let record = UNNotificationAction(identifier: "record", title: "Enregistrer")
        center.setNotificationCategories([UNNotificationCategory(identifier: "call", actions: [record], intentIdentifiers: [])])
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                await self?.poll()
            }
        }
    }

    private func poll() async {
        guard model.settings.callMode != .off else { detector = CallDetector(); return }
        switch detector.update(bundleIDsUsingMic: MicrophoneUsage.bundleIDs()) {
        case .started(let app) where !model.isBusy:
            if model.settings.callMode == .auto {
                await model.start(call: true, title: "Appel \(app)", automatic: true)
            } else { await propose(app) }
        case .ended where model.startedByCall:
            await model.stop()
        default: break
        }
    }

    private func propose(_ app: String) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = "Appel \(app) en cours"
        content.body = "Voulez-vous l'enregistrer ?"
        content.categoryIdentifier = "call"
        content.userInfo = ["app": app]
        try? await center.add(UNNotificationRequest(identifier: "call", content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == "record" else { return }
        let app = response.notification.request.content.userInfo["app"] as? String ?? ""
        _ = await MainActor.run { Task { await self.model.start(call: true, title: "Appel \(app)", automatic: true) } }
    }
}
#endif
