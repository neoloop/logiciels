import Foundation

public enum Exporter {
    public static func markdown(_ recording: Recording, includeTranscript: Bool = true,
                                timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.timeZone = timeZone
        formatter.dateFormat = "d MMMM yyyy 'à' HH:mm"
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.timeZone = timeZone
        iso.dateFormat = "yyyy-MM-dd"

        var out = ["---", "date: \(iso.string(from: recording.createdAt))", "type: \(recording.template.rawValue)",
                   "tags: [verbatim]", "---", "", "# \(recording.title)", "",
                   formatter.string(from: recording.createdAt)
                       + (recording.isText ? "" : " · \(TranscriptText.timestamp(recording.duration))")]
        if let summary = recording.summary {
            out += ["", "## Résumé", "", summary.overview]
            for section in summary.sections where !section.bullets.isEmpty {
                out += ["", "## \(section.heading)", ""] + section.bullets.map { "- \($0)" }
            }
            if !summary.actions.isEmpty {
                out += ["", "## Actions", ""] + summary.actions.map { item in
                    let details = [item.owner, item.due].filter { !$0.isEmpty }.joined(separator: ", ")
                    return "- [\(item.done ? "x" : " ")] \(item.task)" + (details.isEmpty ? "" : " (\(details))")
                }
            }
        }
        if let map = MindMap.build(recording) {
            out += ["", "## Carte mentale", "", "```mermaid", MindMap.mermaid(map), "```"]
        }
        if !recording.notes.isEmpty { out += ["", "## Notes", "", recording.notes] }
        if includeTranscript && !recording.segments.isEmpty {
            out += ["", recording.isText ? "## Texte d'origine" : "## Transcription"]
            for segment in recording.segments {
                if recording.isText { out += ["", segment.text]; continue }
                let who = recording.speakerName(segment.speakerID).map { "**\($0)** " } ?? ""
                out += ["", "\(who)`\(TranscriptText.timestamp(segment.start))`  ", segment.text]
            }
        }
        return out.joined(separator: "\n") + "\n"
    }

    public static func srt(_ recording: Recording) -> String {
        recording.segments.enumerated().map { index, segment in
            let who = recording.speakerName(segment.speakerID).map { "\($0) : " } ?? ""
            return "\(index + 1)\n\(srtTime(segment.start)) --> \(srtTime(max(segment.end, segment.start + 0.5)))\n\(who)\(segment.text)\n"
        }.joined(separator: "\n")
    }

    static func srtTime(_ seconds: TimeInterval) -> String {
        let ms = Int((max(0, seconds) * 1000).rounded())
        let p = TranscriptText.pad
        return "\(p(ms / 3_600_000, 2)):\(p(ms / 60_000 % 60, 2)):\(p(ms / 1000 % 60, 2)),\(p(ms % 1000, 3))"
    }

    /// Nom de fichier accepté par macOS, iOS et iCloud Drive.
    public static func fileName(_ title: String) -> String {
        let cleaned = title.map { "/\\:*?\"<>|".contains($0) || $0.isNewline ? "-" : String($0) }.joined()
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return cleaned.isEmpty ? "Enregistrement" : String(cleaned.prefix(80))
    }
}
