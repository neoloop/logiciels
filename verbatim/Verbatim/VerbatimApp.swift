import SwiftUI

@main
struct VerbatimApp: App {
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @State private var watcher = CallWatcher(model: .shared)
    #endif

    var body: some Scene {
        #if os(macOS)
        Window("Verbatim", id: "main") { content.frame(minWidth: 760, minHeight: 480) }
            .defaultSize(width: 1080, height: 720)
        SwiftUI.Settings { SettingsView().environment(model).frame(width: 520, height: 620) }
        MenuBarExtra {
            MenuBarContent().environment(model)
        } label: {
            Image(systemName: model.isBusy ? "record.circle.fill" : "waveform")
        }
        #else
        WindowGroup { content }
        #endif
    }

    private var content: some View {
        RootView()
            .environment(model)
            .task {
                await model.launch()
                #if os(macOS)
                watcher.start()
                #endif
            }
            .onOpenURL { url in Task { await model.importAudio([url]) } }
            .onChange(of: scenePhase) { _, phase in
                Task {
                    if phase == .active { await model.reload() } else { await model.flush() }
                }
            }
    }
}

#if os(macOS)
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.isBusy {
            Button("Terminer l'enregistrement") { Task { await model.stop() } }
            Button(model.phase == .paused ? "Reprendre" : "Mettre en pause") { model.togglePause() }
        } else {
            Button("Enregistrer un appel") { Task { await model.start(call: true) } }
            Button("Enregistrer avec le micro") { Task { await model.start(call: false) } }
        }
        Divider()
        Button("Ouvrir Verbatim") {
            openWindow(id: "main")
            NSApplication.shared.activate()
        }
        SettingsLink { Text("Réglages…") }
        Divider()
        Button("Quitter") {
            Task {
                await model.stop()
                await model.flush()
                NSApplication.shared.terminate(nil)
            }
        }
    }
}
#endif
