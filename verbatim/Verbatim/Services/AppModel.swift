import AVFoundation
import Observation
import SwiftUI
import VerbatimAudio
import VerbatimCore

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    enum Phase: Equatable { case idle, starting, recording, paused, saving }
    enum Work: Equatable { case waiting, transcribing, summarizing }

    let settings = AppSettings()
    let oneNote = OneNoteClient()
    private(set) var recordings: [Recording] = []
    private(set) var unreadableCount = 0
    private(set) var phase = Phase.idle
    private(set) var elapsed: TimeInterval = 0
    private(set) var level: Float = 0
    private(set) var work: [UUID: Work] = [:]
    var selection: UUID?
    var search = ""
    var message: String?
    var notice: String?

    private var source: (any CaptureSource)?
    private var sinks: [TrackSink] = []
    private var draft: Draft?
    private var ticker: Task<Void, Never>?
    private var queue: [(id: UUID, transcribe: Bool)] = []
    private var worker: Task<Void, Never>?
    private var pendingSaves: [UUID: Task<Void, Never>] = [:]
    private var isDemo = false
    private var hasLaunched = false
    private(set) var startedByCall = false

    private var store: RecordingStore { RecordingStore(root: settings.libraryURL) }
    private var draftsFolder: URL { URL.applicationSupportDirectory.appending(path: "Verbatim/En cours", directoryHint: .isDirectory) }

    var filtered: [Recording] { recordings.filter { $0.matches(search) } }
    var isBusy: Bool { phase != .idle }

    func launch() async {
        // Sur Mac, rouvrir la fenêtre rappelle cette fonction.
        guard !hasLaunched else { return }
        hasLaunched = true
        #if DEBUG
        if CommandLine.arguments.contains("-demo") {
            isDemo = true
            recordings = [Demo.recording]
            if CommandLine.arguments.contains("-open") { selection = Demo.recording.id }
            if let index = CommandLine.arguments.firstIndex(of: "-png"), index + 1 < CommandLine.arguments.count,
               let map = MindMap.build(Demo.recording) {
                try? MindMapImage(root: map).png().write(to: URL(filePath: CommandLine.arguments[index + 1]))
            }
            return
        }
        #endif
        if settings.libraryIsMissing {
            message = "Le dossier des enregistrements est introuvable. Choisissez-le de nouveau dans les réglages ; en attendant, tout est gardé sur cet appareil."
        }
        await reload()
        await recoverDrafts()
        for recording in recordings where recording.state == .pending && recording.deviceID == settings.deviceID {
            enqueue(recording.id, transcribe: true)
        }
    }

    func reload() async {
        guard !isDemo else { return }
        let store = store
        do {
            let listing = try await Task.detached { try store.list() }.value
            // Une modification locale pas encore écrite l'emporte sur la version du disque.
            let local = recordings.filter { pendingSaves[$0.id] != nil || work[$0.id] != nil }
            let kept = Set(local.map(\.id))
            recordings = (local + listing.recordings.filter { !kept.contains($0.id) }).sorted { $0.createdAt > $1.createdAt }
            unreadableCount = listing.unreadable.count
        } catch { message = "Lecture du dossier impossible : \(error.localizedDescription)" }
    }

    // MARK: Enregistrement

    func start(call: Bool, title: String? = nil, automatic: Bool = false) async {
        guard phase == .idle, !isDemo else { return }
        phase = .starting
        startedByCall = automatic
        let now = Date()
        var recording = Recording(title: title ?? "Réunion du \(now.formatted(.dateTime.locale(Locale(identifier: "fr_FR")).day().month(.wide).hour().minute()))",
                                  createdAt: now, source: call ? .call : .microphone,
                                  localeID: settings.localeID, deviceID: settings.deviceID)
        recording.tracks = call
            ? [AudioTrack(file: "micro.m4a", speakerID: Speaker.me.id), AudioTrack(file: "interlocuteurs.m4a", speakerID: Speaker.others.id)]
            : [AudioTrack(file: "audio.m4a")]
        recording.speakers = call ? [.me, .others] : []
        do {
            let draft = try Draft.create(recording, in: draftsFolder)
            self.draft = draft
            sinks = try recording.tracks.map { try TrackSink(url: draft.rawURL($0)) }
            #if os(macOS)
            if call {
                source = CallSource(microphone: sinks[0], system: sinks[1]) { error in
                    Task { @MainActor in
                        AppModel.shared.message = "La capture s'est arrêtée : \(error.localizedDescription)"
                        await AppModel.shared.stop()
                    }
                }
            } else {
                source = MicrophoneSource(sink: sinks[0])
            }
            #else
            source = MicrophoneSource(sink: sinks[0])
            #endif
            try await source?.start()
            phase = .recording
            startTicker()
        } catch {
            sinks.forEach { $0.close() }
            sinks = []
            source = nil
            try? draft?.remove()
            draft = nil
            phase = .idle
            #if os(macOS)
            message = call
                ? "Impossible de capter l'appel. Autorisez Verbatim dans Réglages Système › Confidentialité et sécurité › Enregistrement de l'écran et de l'audio système, puis relancez l'app. (\(error.localizedDescription))"
                : error.localizedDescription
            #else
            message = error.localizedDescription
            #endif
        }
    }

    func togglePause() {
        switch phase {
        case .recording: source?.pause(); phase = .paused; level = 0
        case .paused:
            do { try source?.resume(); phase = .recording } catch { message = error.localizedDescription }
        default: break
        }
    }

    func stop() async {
        guard phase == .recording || phase == .paused, let draft else { return }
        phase = .saving
        ticker?.cancel()
        await source?.stop()
        source = nil
        sinks.forEach { $0.close() }
        sinks = []
        self.draft = nil
        level = 0
        if let id = await finalize(draft) {
            selection = id
            enqueue(id, transcribe: true)
        }
        elapsed = 0
        startedByCall = false
        phase = .idle
    }

    private func startTicker() {
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, !Task.isCancelled else { return }
                let states = sinks.map(\.snapshot)
                elapsed = states.map(\.duration).max() ?? 0
                level = phase == .recording ? states.map(\.level).max() ?? 0 : 0
                if let failure = states.compactMap(\.failure).first {
                    message = "Écriture de l'audio impossible : \(failure.localizedDescription)"
                    Task { await self.stop() }
                    return
                }
            }
        }
    }

    /// Le brouillon n'est effacé qu'une fois tout copié dans le dossier.
    private func finalize(_ draft: Draft) async -> UUID? {
        let store = store
        do {
            let recording = try await Task.detached {
                var recording = draft.recording
                var tracks: [AudioTrack] = []
                for track in recording.tracks {
                    let encoded = draft.folder.appending(path: track.file)
                    do {
                        recording.duration = max(recording.duration, try AudioConversion.encode(raw: draft.rawURL(track), to: encoded))
                    } catch AudioError.empty { continue }
                    try store.addAudio(from: encoded, named: track.file, to: recording)
                    tracks.append(track)
                }
                guard !tracks.isEmpty else { throw AudioError.empty }
                recording.tracks = tracks
                try store.save(recording)
                try? draft.remove()
                return recording
            }.value
            recordings.removeAll { $0.id == recording.id }
            recordings.append(recording)
            recordings.sort { $0.createdAt > $1.createdAt }
            return recording.id
        } catch AudioError.empty {
            try? draft.remove()
            message = AudioError.empty.localizedDescription
        } catch {
            message = "Enregistrement gardé sur l'appareil, mais sa copie a échoué : \(error.localizedDescription). Nouvel essai au prochain lancement."
        }
        return nil
    }

    private func recoverDrafts() async {
        for draft in Draft.pending(in: draftsFolder) where draft.recording.id != self.draft?.recording.id {
            if let id = await finalize(draft) { enqueue(id, transcribe: true) }
        }
    }

    func importAudio(_ urls: [URL]) async {
        let store = store
        for url in urls {
            let locale = settings.localeID, device = settings.deviceID
            do {
                let recording = try await Task.detached {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let duration = try AudioConversion.duration(of: url)
                    let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
                    let name = "audio.\(url.pathExtension.lowercased())"
                    let recording = Recording(title: url.deletingPathExtension().lastPathComponent, createdAt: created,
                                              duration: duration, source: .imported, localeID: locale,
                                              tracks: [AudioTrack(file: name)], deviceID: device)
                    try store.addAudio(from: url, named: name, to: recording)
                    try store.save(recording)
                    return recording
                }.value
                recordings.append(recording)
                recordings.sort { $0.createdAt > $1.createdAt }
                selection = recording.id
                enqueue(recording.id, transcribe: true)
            } catch { message = "Import de « \(url.lastPathComponent) » impossible : \(error.localizedDescription)" }
        }
    }

    /// - Returns: faux si le texte n'a pas pu être enregistré ; la saisie doit alors rester affichée.
    func addText(_ text: String, title: String, template: SummaryTemplate) async -> Bool {
        guard let recording = Recording.fromText(text, title: title, template: template, deviceID: settings.deviceID) else { return false }
        let store = store
        do { try await Task.detached { try store.save(recording) }.value } catch {
            message = "Sauvegarde impossible : \(error.localizedDescription)"
            return false
        }
        recordings.insert(recording, at: 0)
        recordings.sort { $0.createdAt > $1.createdAt }
        selection = recording.id
        enqueue(recording.id, transcribe: false)
        return true
    }

    // MARK: Transcription et résumé

    func enqueue(_ id: UUID, transcribe: Bool) {
        guard work[id] == nil, !isDemo else { return }
        work[id] = .waiting
        queue.append((id, transcribe))
        guard worker == nil else { return }
        worker = Task {
            #if os(iOS)
            // Au-delà du délai accordé par iOS, le travail reprend au retour dans l'app.
            var background = UIBackgroundTaskIdentifier.invalid
            func endBackground() {
                UIApplication.shared.endBackgroundTask(background)
                background = .invalid
            }
            background = UIApplication.shared.beginBackgroundTask { endBackground() }
            defer { if background != .invalid { endBackground() } }
            #endif
            while !queue.isEmpty {
                let job = queue.removeFirst()
                await process(job.id, transcribe: job.transcribe)
                work[job.id] = nil
            }
            worker = nil
        }
    }

    private func process(_ id: UUID, transcribe: Bool) async {
        guard let recording = recordings.first(where: { $0.id == id }) else { return }
        if transcribe {
            work[id] = .transcribing
            do {
                var tracks: [[Segment]] = []
                for track in recording.tracks {
                    let pieces = try await Transcriber.transcribe(store.audioURL(track, in: recording), localeID: recording.localeID)
                    tracks.append(TranscriptBuilder.segments(from: pieces, speakerID: track.speakerID))
                }
                let segments = tracks.count == 2 ? TranscriptBuilder.merge(mic: tracks[0], system: tracks[1]) : tracks.first ?? []
                update(id) { $0.segments = segments; $0.state = .transcribed; $0.failure = nil }
            } catch {
                update(id) { $0.state = .failed; $0.failure = error.localizedDescription }
                return
            }
        }
        if settings.engine == .none && !transcribe {
            update(id) { $0.failure = "Choisissez un moteur de résumé dans les réglages." }
            return
        }
        guard settings.engine != .none, let current = recordings.first(where: { $0.id == id }), !current.segments.isEmpty else { return }
        work[id] = .summarizing
        do {
            let summary = try await summarize(current)
            update(id) {
                var summary = summary
                summary.keepProgress(from: $0.summary)
                $0.summary = summary
                $0.failure = nil
                if !$0.titleIsCustom && !summary.title.isEmpty { $0.title = summary.title }
            }
        } catch { update(id) { $0.failure = "Résumé impossible : \(error.localizedDescription)" } }
    }

    private func summarize(_ recording: Recording) async throws -> Summary {
        switch settings.engine {
        case .claude:
            guard !settings.claudeKey.isEmpty else { throw SummaryError.http(401, "") }
            let request = try ClaudeAPI.request(recording: recording, apiKey: settings.claudeKey)
            let (data, response) = try await URLSession.shared.data(for: request)
            return try ClaudeAPI.parse(data, status: (response as? HTTPURLResponse)?.statusCode ?? 0)
        case .apple, .none:
            if let reason = LocalSummarizer.unavailableReason { throw OneTimeError(reason) }
            return try await LocalSummarizer.summarize(recording)
        }
    }

    // MARK: Modifications

    func update(_ id: UUID, _ change: (inout Recording) -> Void) {
        guard let index = recordings.firstIndex(where: { $0.id == id }) else { return }
        change(&recordings[index])
        guard !isDemo else { return }
        // La frappe déclenche beaucoup de modifications : une seule écriture après une courte pause.
        pendingSaves[id]?.cancel()
        pendingSaves[id] = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await write(id)
        }
    }

    func flush() async {
        for id in pendingSaves.keys {
            pendingSaves[id]?.cancel()
            await write(id)
        }
    }

    private func write(_ id: UUID) async {
        guard let recording = recordings.first(where: { $0.id == id }) else { pendingSaves[id] = nil; return }
        let store = store
        do { try await Task.detached { try store.save(recording) }.value } catch {
            message = "Sauvegarde impossible : \(error.localizedDescription)"
        }
        if recordings.first(where: { $0.id == id }) == recording { pendingSaves[id] = nil }
    }

    func delete(_ id: UUID) {
        guard let recording = recordings.first(where: { $0.id == id }), work[id] == nil else { return }
        pendingSaves[id]?.cancel()
        pendingSaves[id] = nil
        do {
            if !isDemo { try store.delete(recording) }
            recordings.removeAll { $0.id == id }
            if selection == id { selection = nil }
        } catch { message = "Suppression impossible : \(error.localizedDescription)" }
    }

    func audioURLs(_ recording: Recording) -> [URL] { recording.tracks.map { store.audioURL($0, in: recording) } }

    // MARK: Envois

    func sendToObsidian(_ recording: Recording) async {
        guard let vault = settings.vaultURL else {
            message = "Choisissez d'abord votre coffre Obsidian dans les réglages."
            return
        }
        do {
            try await Task.detached { _ = try Obsidian.send(recording, vault: vault) }.value
            notice = "Envoyé dans Obsidian"
        } catch { message = "Envoi vers Obsidian impossible : \(error.localizedDescription)" }
    }

    func sendToOneNote(_ recording: Recording) async {
        do {
            try await oneNote.send(recording, clientID: settings.oneNoteClientID)
            notice = "Envoyé dans OneNote"
        } catch { message = error.localizedDescription }
    }
}

struct OneTimeError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

#if DEBUG
enum Demo {
    static let recording = Recording(
        title: "Lancement du nouveau site", createdAt: Date(timeIntervalSince1970: 1_797_000_000), duration: 1_934, source: .call,
        state: .transcribed, speakers: [.me, Speaker(id: "autres", name: "Léa et Karim")],
        segments: [
            Segment(start: 4, end: 11, text: "Bonjour à tous. On fait le point sur le lancement du site, prévu le 15 janvier.", speakerID: "moi"),
            Segment(start: 13, end: 27, text: "Les maquettes sont validées. Il reste la page de paiement, que je termine cette semaine.", speakerID: "autres"),
            Segment(start: 29, end: 38, text: "Parfait. On garde donc la date, et on prévient les clients une semaine avant.", speakerID: "moi"),
            Segment(start: 41, end: 55, text: "Je prépare le message. Est-ce qu'on ouvre aussi la version anglaise dès le départ ?", speakerID: "autres"),
        ],
        summary: Summary(
            title: "Lancement du nouveau site",
            overview: "Le lancement reste fixé au 15 janvier. Les maquettes sont validées et seule la page de paiement est à terminer. Les clients seront prévenus une semaine avant.",
            sections: [
                SummarySection(heading: "Points abordés", bullets: ["Maquettes validées", "Page de paiement à terminer", "Annonce aux clients"]),
                SummarySection(heading: "Décisions", bullets: ["Date du 15 janvier maintenue", "Annonce une semaine avant"]),
                SummarySection(heading: "Questions ouvertes", bullets: ["Ouvrir la version anglaise dès le départ ?"]),
            ],
            actions: [
                ActionItem(task: "Terminer la page de paiement", owner: "Léa", due: "cette semaine"),
                ActionItem(task: "Rédiger le message aux clients", owner: "Karim"),
            ],
            engine: "Démonstration"))
}
#endif
