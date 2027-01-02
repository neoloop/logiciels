import Foundation

public struct Speaker: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public init(id: String, name: String) { self.id = id; self.name = name }

    public static let me = Speaker(id: "moi", name: "Moi")
    public static let others = Speaker(id: "autres", name: "Interlocuteurs")
}

public struct Segment: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var start: TimeInterval
    public var end: TimeInterval
    public var text: String
    public var speakerID: String?

    public init(id: UUID = UUID(), start: TimeInterval, end: TimeInterval, text: String, speakerID: String? = nil) {
        self.id = id; self.start = start; self.end = end; self.text = text; self.speakerID = speakerID
    }
}

public struct AudioTrack: Codable, Hashable, Sendable {
    public var file: String
    /// Interlocuteur connu d'avance (micro = moi, son du Mac = les autres).
    public var speakerID: String?
    public init(file: String, speakerID: String? = nil) { self.file = file; self.speakerID = speakerID }
}

public struct ActionItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var task: String
    public var owner: String
    public var due: String
    public var done: Bool
    public init(id: UUID = UUID(), task: String, owner: String = "", due: String = "", done: Bool = false) {
        self.id = id; self.task = task; self.owner = owner; self.due = due; self.done = done
    }
}

public struct SummarySection: Codable, Hashable, Sendable {
    public var heading: String
    public var bullets: [String]
    public init(heading: String, bullets: [String]) { self.heading = heading; self.bullets = bullets }
}

public struct Summary: Codable, Hashable, Sendable {
    public var title: String
    public var overview: String
    public var sections: [SummarySection]
    public var actions: [ActionItem]
    public var engine: String

    public init(title: String, overview: String, sections: [SummarySection], actions: [ActionItem], engine: String) {
        self.title = title; self.overview = overview; self.sections = sections
        self.actions = actions; self.engine = engine
    }

    /// Après un nouveau résumé, une tâche au texte inchangé garde son identité et sa case cochée.
    public mutating func keepProgress(from old: Summary?) {
        var previous = old?.actions ?? []
        for index in actions.indices {
            guard let match = previous.firstIndex(where: { $0.task.foldedForSearch == actions[index].task.foldedForSearch }) else { continue }
            actions[index].id = previous[match].id
            actions[index].done = previous[match].done
            previous.remove(at: match)
        }
    }
}

public enum SummaryTemplate: String, Codable, CaseIterable, Identifiable, Sendable {
    case meeting, interview, lecture, memo
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .meeting: "Réunion"
        case .interview: "Entretien"
        case .lecture: "Cours ou conférence"
        case .memo: "Note personnelle"
        }
    }

    public var guidance: String {
        switch self {
        case .meeting:
            "C'est une réunion. Rubriques attendues : Points abordés, Décisions, Questions ouvertes."
        case .interview:
            "C'est un entretien. Rubriques attendues : Profil et contexte, Réponses clés, Points à creuser."
        case .lecture:
            "C'est un cours ou une conférence. Rubriques attendues : Notions clés, Explications et exemples, À réviser."
        case .memo:
            "C'est une note dictée par une seule personne. Rubriques attendues : Idées principales, À retenir."
        }
    }
}

public struct Recording: Codable, Identifiable, Hashable, Sendable {
    public enum Source: String, Codable, Sendable { case microphone, call, imported, text }
    public enum State: String, Codable, Sendable { case pending, transcribed, failed }

    public var id: UUID
    public var title: String
    /// Vrai si l'utilisateur a choisi le titre : le résumé ne doit plus l'écraser.
    public var titleIsCustom: Bool
    public var createdAt: Date
    public var duration: TimeInterval
    public var source: Source
    public var state: State
    public var failure: String?
    public var localeID: String
    public var template: SummaryTemplate
    public var tracks: [AudioTrack]
    public var speakers: [Speaker]
    public var segments: [Segment]
    public var summary: Summary?
    public var notes: String
    /// Appareil d'origine : lui seul lance la transcription automatique.
    public var deviceID: String

    public init(id: UUID = UUID(), title: String, titleIsCustom: Bool = false, createdAt: Date = Date(),
                duration: TimeInterval = 0, source: Source, state: State = .pending, localeID: String = "fr-FR",
                template: SummaryTemplate = .meeting, tracks: [AudioTrack] = [], speakers: [Speaker] = [],
                segments: [Segment] = [], summary: Summary? = nil, notes: String = "", deviceID: String = "") {
        self.id = id; self.title = title; self.titleIsCustom = titleIsCustom; self.createdAt = createdAt
        self.duration = duration; self.source = source; self.state = state; self.localeID = localeID
        self.template = template; self.tracks = tracks; self.speakers = speakers; self.segments = segments
        self.summary = summary; self.notes = notes; self.deviceID = deviceID
    }

    /// Réunion créée à partir d'un texte collé : ni audio, ni horodatage.
    public var isText: Bool { source == .text }

    /// Un segment par paragraphe du texte collé. `nil` si le texte est vide.
    public static func fromText(_ text: String, title: String, template: SummaryTemplate, now: Date = Date(),
                                deviceID: String = "") -> Recording? {
        let segments = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            .map { Segment(start: 0, end: 0, text: $0) }
        guard !segments.isEmpty else { return nil }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return Recording(title: title.isEmpty ? "Texte collé" : title, titleIsCustom: !title.isEmpty, createdAt: now,
                         source: .text, state: .transcribed, template: template, segments: segments, deviceID: deviceID)
    }

    public func speakerName(_ id: String?) -> String? {
        guard let id else { return nil }
        return speakers.first { $0.id == id }?.name ?? id
    }

    public func matches(_ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace).map { String($0).foldedForSearch }
        guard !words.isEmpty else { return true }
        var parts = [title, notes, summary?.overview ?? ""]
        parts += segments.map(\.text)
        parts += speakers.map(\.name)
        parts += summary?.sections.flatMap { [$0.heading] + $0.bullets } ?? []
        parts += summary?.actions.flatMap { [$0.task, $0.owner] } ?? []
        let haystack = parts.joined(separator: "\n").foldedForSearch
        return words.allSatisfy { haystack.contains($0) }
    }
}

extension String {
    var foldedForSearch: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
    }
}
