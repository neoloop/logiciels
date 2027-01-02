import SwiftUI
import VerbatimCore

struct RecordingView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case summary = "Résumé", map = "Carte", transcript = "Texte", notes = "Notes"
        var id: String { rawValue }
    }

    @Environment(AppModel.self) private var model
    let recording: Recording
    @State private var tab: Tab = {
        #if DEBUG
        if let index = CommandLine.arguments.firstIndex(of: "-tab"), index + 1 < CommandLine.arguments.count {
            return Tab(rawValue: CommandLine.arguments[index + 1]) ?? .summary
        }
        #endif
        return .summary
    }()
    @State private var player = Player()

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Titre", text: edit(\.title) { $0.titleIsCustom = true }, axis: .vertical)
                    .font(.title2.bold()).textFieldStyle(.plain)
                Picker("Affichage", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                if let work = model.work[recording.id] {
                    WorkLabel(work: work).font(.subheadline).foregroundStyle(.secondary)
                } else if let failure = recording.failure {
                    HStack {
                        Label(failure, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Spacer()
                        Button("Réessayer") { model.enqueue(recording.id, transcribe: recording.state != .transcribed) }
                    }
                    .font(.subheadline)
                }
            }
            .padding()
            Divider()
            switch tab {
            case .summary: SummaryTab(recording: recording)
            case .map: MindMapTab(recording: recording)
            case .transcript: TranscriptTab(recording: recording, player: player)
            case .notes:
                TextEditor(text: edit(\.notes))
                    .font(.body).scrollContentBackground(.hidden).padding()
                    .overlay(alignment: .topLeading) {
                        if recording.notes.isEmpty {
                            Text("Vos notes. Elles sont prises en compte dans le résumé.")
                                .foregroundStyle(.tertiary).padding(24).allowsHitTesting(false)
                        }
                    }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !recording.isText { PlayerBar(player: player, duration: recording.duration) }
        }
        .task(id: recording.id) { await player.load(model.audioURLs(recording)) }
        .onDisappear { player.stop() }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem { sendMenu } ; ToolbarItem { redoMenu } }
    }

    private var sendMenu: some View {
        Menu("Envoyer", systemImage: "square.and.arrow.up") {
            Button("Vers Obsidian", systemImage: "diamond") { Task { await model.sendToObsidian(recording) } }
            Button("Vers OneNote", systemImage: "book.closed") { Task { await model.sendToOneNote(recording) } }
            Divider()
            ShareLink("Partager le compte rendu", item: Exporter.markdown(recording, includeTranscript: false))
            ShareLink(recording.isText ? "Partager avec le texte d'origine" : "Partager avec la transcription", item: Exporter.markdown(recording))
            if !recording.isText { ShareLink("Partager les sous-titres (SRT)", item: Exporter.srt(recording)) }
        }
        .disabled(recording.segments.isEmpty)
    }

    private var redoMenu: some View {
        Menu("Refaire", systemImage: "arrow.clockwise") {
            Picker("Type", selection: edit(\.template)) {
                ForEach(SummaryTemplate.allCases) { Text($0.label).tag($0) }
            }
            Button("Refaire le résumé") { model.enqueue(recording.id, transcribe: false) }.disabled(recording.segments.isEmpty)
            if !recording.isText {
                Button("Refaire la transcription et le résumé") { model.enqueue(recording.id, transcribe: true) }
            }
        }
        .disabled(model.work[recording.id] != nil)
    }

    private func edit<Value>(_ path: WritableKeyPath<Recording, Value>, also: @escaping (inout Recording) -> Void = { _ in }) -> Binding<Value> {
        Binding(get: { recording[keyPath: path] }, set: { value in
            model.update(recording.id) { $0[keyPath: path] = value; also(&$0) }
        })
    }
}

struct SummaryTab: View {
    @Environment(AppModel.self) private var model
    let recording: Recording

    var body: some View {
        if let summary = recording.summary {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(summary.overview).font(.title3).fixedSize(horizontal: false, vertical: true)
                    if !summary.actions.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Actions").font(.headline)
                            ForEach(summary.actions) { ActionRow(item: $0, toggle: toggle) }
                        }
                    }
                    ForEach(Array(summary.sections.enumerated()), id: \.offset) { _, section in
                        if !section.bullets.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(section.heading).font(.headline)
                                ForEach(Array(section.bullets.enumerated()), id: \.offset) { _, bullet in
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text("•").foregroundStyle(.secondary)
                                        Text(bullet)
                                    }
                                }
                            }
                        }
                    }
                    Text("Résumé par \(summary.engine). À relire avant de le diffuser.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .textSelection(.enabled)
                .frame(maxWidth: 720, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
        } else {
            EmptyResult(recording: recording, title: "Pas encore de résumé")
        }
    }

    private func toggle(_ id: UUID) {
        model.update(recording.id) { recording in
            guard let index = recording.summary?.actions.firstIndex(where: { $0.id == id }) else { return }
            recording.summary?.actions[index].done.toggle()
        }
    }
}

struct ActionRow: View {
    let item: ActionItem
    let toggle: (UUID) -> Void

    var body: some View {
        Button { toggle(item.id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle").foregroundStyle(item.done ? .green : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.task).strikethrough(item.done).foregroundStyle(item.done ? .secondary : .primary)
                    let details = [item.owner, item.due].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !details.isEmpty { Text(details).font(.subheadline).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(item.done ? "Fait" : "À faire")
    }
}

struct EmptyResult: View {
    @Environment(AppModel.self) private var model
    let recording: Recording
    let title: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "text.badge.star")
        } description: {
            if recording.state == .transcribed && recording.segments.isEmpty { Text("Aucune parole n'a été reconnue dans cet enregistrement.") }
        } actions: {
            if model.work[recording.id] == nil {
                Button(recording.segments.isEmpty ? "Transcrire" : "Résumer") {
                    model.enqueue(recording.id, transcribe: recording.segments.isEmpty)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

struct TranscriptTab: View {
    @Environment(AppModel.self) private var model
    let recording: Recording
    let player: Player
    @State private var renamed: Speaker?
    @State private var newName = ""

    var body: some View {
        if recording.segments.isEmpty {
            EmptyResult(recording: recording, title: "Pas encore de transcription")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if recording.isText {
                        ForEach(recording.segments) { Text($0.text).textSelection(.enabled) }
                    } else { ForEach(recording.segments) { segment in
                        let isCurrent = player.isPlaying && player.time >= segment.start && player.time < segment.end
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                speakerMenu(segment)
                                Button(TranscriptText.timestamp(segment.start)) { player.play(from: segment.start) }
                                    .buttonStyle(.plain).monospacedDigit().foregroundStyle(.secondary)
                                    .accessibilityHint("Écouter ce passage")
                            }
                            .font(.subheadline)
                            Text(segment.text).textSelection(.enabled)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isCurrent ? Color.accentColor.opacity(0.14) : .clear, in: .rect(cornerRadius: 8))
                    } }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .alert("Nom de l'interlocuteur", isPresented: .init(get: { renamed != nil }, set: { if !$0 { renamed = nil } })) {
                TextField("Nom", text: $newName)
                Button("Enregistrer", action: rename)
                Button("Annuler", role: .cancel) {}
            }
        }
    }

    private func speakerMenu(_ segment: Segment) -> some View {
        Menu(recording.speakerName(segment.speakerID) ?? "Qui parle ?") {
            ForEach(recording.speakers) { speaker in
                Button(speaker.name) { assign(speaker.id, to: segment.id) }
            }
            Divider()
            Button("Nouvel interlocuteur") {
                let speaker = Speaker(id: UUID().uuidString, name: "Interlocuteur \(recording.speakers.count + 1)")
                model.update(recording.id) { $0.speakers.append(speaker) }
                assign(speaker.id, to: segment.id)
                newName = ""
                renamed = speaker
            }
            if let current = recording.speakers.first(where: { $0.id == segment.speakerID }) {
                Button("Renommer « \(current.name) »") { newName = current.name; renamed = current }
            }
        }
        .fixedSize()
    }

    private func assign(_ speaker: String, to segment: UUID) {
        model.update(recording.id) { recording in
            guard let index = recording.segments.firstIndex(where: { $0.id == segment }) else { return }
            recording.segments[index].speakerID = speaker
        }
    }

    private func rename() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = renamed?.id, !name.isEmpty else { return }
        model.update(recording.id) { recording in
            guard let index = recording.speakers.firstIndex(where: { $0.id == id }) else { return }
            recording.speakers[index].name = name
        }
    }
}
