import SwiftUI
import VerbatimCore

/// Crée une réunion à partir d'un texte : résumé, notes ou transcription venus d'une autre app.
struct PasteTextView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var text = ""
    @State private var template = SummaryTemplate.meeting
    @State private var isSaving = false

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Titre (facultatif)", text: $title)
                    Picker("Type", selection: $template) {
                        ForEach(SummaryTemplate.allCases) { Text($0.label).tag($0) }
                    }
                }
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 240)
                        .accessibilityLabel("Texte de la réunion")
                    PasteButton(payloadType: String.self) { strings in
                        let pasted = strings.joined(separator: "\n")
                        Task { @MainActor in text += isEmpty ? pasted : "\n" + pasted }
                    }
                } header: { Text("Résumé, notes ou transcription") } footer: {
                    Text("Verbatim en tire le compte rendu, les tâches et la carte mentale.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Coller un texte")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Créer") {
                        isSaving = true
                        Task {
                            if await model.addText(text, title: title, template: template) { dismiss() }
                            isSaving = false
                        }
                    }
                    .disabled(isEmpty || isSaving)
                }
            }
        }
        .interactiveDismissDisabled(!isEmpty)
        #if os(macOS)
        .frame(width: 560, height: 560)
        #endif
    }
}
