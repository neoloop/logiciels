import SwiftUI
import VerbatimAudio

struct SettingsView: View {
    enum Folder { case library, vault }

    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var locales: [Locale] = []
    @State private var choosing = Folder.library
    @State private var isChoosing = false

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section {
                LabeledContent("Dossier", value: settings.libraryURL.lastPathComponent)
                Button("Choisir un dossier…") { choosing = .library; isChoosing = true }.disabled(model.isBusy || !model.work.isEmpty)
            } header: { Text("Enregistrements") } footer: {
                Text("Pour retrouver vos réunions sur l'iPhone et le Mac, choisissez le même dossier iCloud Drive sur les deux.")
            }
            Section("Transcription") {
                Picker("Langue parlée", selection: $settings.localeID) {
                    if !locales.contains(where: { $0.identifier(.bcp47) == settings.localeID }) {
                        Text(settings.localeID).tag(settings.localeID)
                    }
                    ForEach(locales, id: \.identifier) { locale in
                        Text(Locale(identifier: "fr_FR").localizedString(forIdentifier: locale.identifier) ?? locale.identifier)
                            .tag(locale.identifier(.bcp47))
                    }
                }
            }
            Section {
                Picker("Moteur", selection: $settings.engine) {
                    ForEach(SummaryEngine.allCases) { Text($0.label).tag($0) }
                }
                if settings.engine == .claude { SecureField("Clé API", text: $settings.claudeKey) }
                if settings.engine == .apple, let reason = LocalSummarizer.unavailableReason {
                    Label(reason, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            } header: { Text("Résumé") } footer: {
                if settings.engine == .claude {
                    Text("La transcription est envoyée à Anthropic, qui facture l'usage à votre compte. L'audio reste sur vos appareils.")
                } else { Text("La transcription et le résumé se font sur l'appareil.") }
            }
            #if os(macOS)
            Section {
                Picker("Quand un appel commence", selection: $settings.callMode) {
                    ForEach(CallMode.allCases) { Text($0.label).tag($0) }
                }
            } header: { Text("Appels") } footer: { Text("Zoom, Teams, Webex, Slack, WhatsApp, FaceTime et les appels dans le navigateur.") }
            #endif
            Section {
                LabeledContent("Coffre", value: settings.vaultURL?.lastPathComponent ?? "Non choisi")
                Button("Choisir le coffre…") { choosing = .vault; isChoosing = true }
            } header: { Text("Obsidian") } footer: {
                Text("Chaque réunion devient une note, avec sa carte mentale. Les tâches s'ajoutent à « Tâches de réunion ».")
            }
            Section {
                TextField("ID d'application Microsoft", text: $settings.oneNoteClientID).autocorrectionDisabled()
                if model.oneNote.isConnected {
                    LabeledContent("État", value: "Connecté")
                    Button("Se déconnecter", role: .destructive) { model.oneNote.disconnect() }
                } else if let code = model.oneNote.pendingCode {
                    LabeledContent("Code à saisir") { Text(code.user_code).font(.title3.monospaced()).textSelection(.enabled) }
                    if let url = URL(string: code.verification_uri) { Button("Ouvrir la page Microsoft") { openURL(url) } }
                } else {
                    Button("Se connecter") { model.oneNote.connect(clientID: settings.oneNoteClientID) }
                        .disabled(settings.oneNoteClientID.isEmpty)
                }
                if let error = model.oneNote.loginError { Text(error).foregroundStyle(.red) }
            } header: { Text("OneNote") } footer: {
                Text("Les comptes rendus arrivent dans la section « Verbatim » de votre bloc-notes par défaut. Le LISEZMOI explique comment obtenir l'ID.")
            }
        }
        .formStyle(.grouped)
        .task {
            locales = await Transcriber.supportedLocales()
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            do {
                let url = try result.get()
                if choosing == .vault { try settings.chooseVault(url) } else {
                    Task { await model.flush(); do { try settings.chooseLibrary(url) } catch { model.message = error.localizedDescription }; await model.reload() }
                }
            } catch { model.message = "Dossier inaccessible : \(error.localizedDescription)" }
        }
    }
}
