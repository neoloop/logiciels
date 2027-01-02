import SwiftUI
import UniformTypeIdentifiers
import VerbatimCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var isImporting = false
    #if DEBUG
    @State private var isPasting = CommandLine.arguments.contains("-coller")
    #else
    @State private var isPasting = false
    #endif
    @State private var showsSettings = false
    @State private var toDelete: Recording?

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.selection) {
                ForEach(model.filtered) { recording in
                    RecordingRow(recording: recording, work: model.work[recording.id])
                        .tag(recording.id)
                        .swipeActions { Button("Supprimer", role: .destructive) { toDelete = recording } }
                        .contextMenu { Button("Supprimer…", role: .destructive) { toDelete = recording } }
                }
                if model.unreadableCount > 0 {
                    Text("\(model.unreadableCount) enregistrement(s) en cours de téléchargement ou illisible(s)")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .overlay {
                if model.recordings.isEmpty {
                    ContentUnavailableView("Aucun enregistrement", systemImage: "waveform",
                                           description: Text("Enregistrez une réunion ou importez un fichier audio, par exemple exporté de Plaud. Vous pouvez aussi coller un résumé."))
                } else if model.filtered.isEmpty {
                    ContentUnavailableView.search(text: model.search)
                }
            }
            .searchable(text: $model.search, prompt: "Rechercher partout")
            .refreshable { await model.reload() }
            .navigationTitle("Verbatim")
            .safeAreaInset(edge: .bottom) { RecordBar() }
            .toolbar {
                ToolbarItem {
                    Button("Importer un fichier audio", systemImage: "square.and.arrow.down") { isImporting = true }
                }
                ToolbarItem {
                    Button("Coller un texte", systemImage: "doc.on.clipboard") { isPasting = true }
                }
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    Button("Réglages", systemImage: "gearshape") { showsSettings = true }
                }
                #endif
            }
            .navigationSplitViewColumnWidth(min: 260, ideal: 310)
        } detail: {
            if let id = model.selection, let recording = model.recordings.first(where: { $0.id == id }) {
                RecordingView(recording: recording).id(id)
            } else {
                ContentUnavailableView("Choisissez un enregistrement", systemImage: "text.bubble")
            }
        }
        .sheet(isPresented: $isPasting) { PasteTextView() }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await model.importAudio(urls) } }
        }
        #if os(iOS)
        .sheet(isPresented: $showsSettings) {
            NavigationStack {
                SettingsView()
                    .navigationTitle("Réglages")
                    .toolbar { Button("OK") { showsSettings = false } }
            }
        }
        #endif
        .confirmationDialog("Supprimer « \(toDelete?.title ?? "") » ?", isPresented: .init(
            get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible, presenting: toDelete) { recording in
            Button("Supprimer l'audio et le compte rendu", role: .destructive) { model.delete(recording.id) }
        } message: { _ in Text("Cette suppression vaut pour tous vos appareils.") }
        .alert("Verbatim", isPresented: .init(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK") {}
        } message: { Text(model.message ?? "") }
        .overlay(alignment: .top) {
            if let notice = model.notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: .capsule)
                    .padding(.top, 8)
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(2.5))
                        if !Task.isCancelled { model.notice = nil }
                    }
            }
        }
    }
}

struct RecordingRow: View {
    let recording: Recording
    let work: AppModel.Work?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(recording.title).font(.headline).lineLimit(2)
            HStack(spacing: 6) {
                Text(recording.createdAt, format: .dateTime.day().month().hour().minute())
                Text("·")
                if recording.isText { Text("Texte") } else {
                    Text(TranscriptText.timestamp(recording.duration)).monospacedDigit()
                }
                Spacer()
                if let work { WorkLabel(work: work) } else if recording.failure != nil {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        .accessibilityLabel("Traitement incomplet")
                }
            }
            .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct WorkLabel: View {
    let work: AppModel.Work
    var body: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            switch work {
            case .waiting: Text("En attente")
            case .transcribing: Text("Transcription")
            case .summarizing: Text("Résumé")
            }
        }
    }
}

struct RecordBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            switch model.phase {
            case .idle:
                #if os(macOS)
                Button { Task { await model.start(call: true) } } label: {
                    Label("Enregistrer un appel", systemImage: "phone.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(.red)
                Button { Task { await model.start(call: false) } } label: {
                    Label("Micro seul", systemImage: "mic.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                #else
                Button { Task { await model.start(call: false) } } label: {
                    Label("Enregistrer", systemImage: "mic.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).tint(.red)
                #endif
            case .starting, .saving:
                ProgressView(model.phase == .saving ? "Sauvegarde…" : "Démarrage…")
            case .recording, .paused:
                HStack(spacing: 14) {
                    Text(TranscriptText.timestamp(model.elapsed)).font(.title2.weight(.semibold)).monospacedDigit()
                    ProgressView(value: Double(model.level)).tint(.red)
                        .accessibilityLabel("Niveau du micro")
                    Button(model.phase == .paused ? "Reprendre" : "Pause", systemImage: model.phase == .paused ? "play.fill" : "pause.fill") {
                        model.togglePause()
                    }
                    Button("Terminer", systemImage: "stop.fill") { Task { await model.stop() } }
                        .buttonStyle(.borderedProminent).tint(.red)
                }
                .labelStyle(.iconOnly).buttonStyle(.bordered).controlSize(.large)
            }
        }
        .padding()
        .background(.bar)
    }
}
