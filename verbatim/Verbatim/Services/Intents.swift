import AppIntents

/// Pour Siri, Raccourcis et le bouton Action de l'iPhone.
struct StartRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "Démarrer un enregistrement"
    static let supportedModes: IntentModes = .foreground

    @MainActor func perform() async throws -> some IntentResult {
        await AppModel.shared.start(call: false)
        return .result()
    }
}

struct StopRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "Terminer l'enregistrement"

    @MainActor func perform() async throws -> some IntentResult {
        await AppModel.shared.stop()
        return .result()
    }
}

struct VerbatimShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartRecordingIntent(), phrases: ["Démarrer un enregistrement avec \(.applicationName)"],
                    shortTitle: "Enregistrer", systemImageName: "record.circle")
        AppShortcut(intent: StopRecordingIntent(), phrases: ["Terminer l'enregistrement avec \(.applicationName)"],
                    shortTitle: "Terminer", systemImageName: "stop.circle")
    }
}
