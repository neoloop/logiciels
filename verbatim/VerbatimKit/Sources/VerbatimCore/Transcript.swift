import Foundation

public struct TimedText: Hashable, Sendable {
    public var text: String
    public var start: TimeInterval
    public var end: TimeInterval
    public init(_ text: String, _ start: TimeInterval, _ end: TimeInterval) {
        self.text = text; self.start = start; self.end = end
    }
}

public enum TranscriptBuilder {
    /// Regroupe les mots horodatés en paragraphes : coupe sur un silence, ou en fin de phrase une fois le paragraphe assez long.
    public static func segments(from pieces: [TimedText], speakerID: String?,
                                pause: TimeInterval = 1.2, softLimit: Int = 280) -> [Segment] {
        var result: [Segment] = []
        var text = "", start = 0.0, end = 0.0
        func flush() {
            let clean = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !clean.isEmpty {
                result.append(Segment(start: start, end: end, text: clean, speakerID: speakerID))
            }
            text = ""
        }
        for piece in pieces {
            if !text.isEmpty {
                let endsSentence = text.trimmingCharacters(in: .whitespacesAndNewlines).last.map { ".?!…".contains($0) } ?? false
                if piece.start - end > pause || (endsSentence && text.count >= softLimit) { flush() }
            }
            if text.isEmpty { start = piece.start }
            text += piece.text
            end = max(piece.end, piece.start)
        }
        flush()
        return result
    }

    /// Fusionne micro et son du Mac. Sans casque, le micro capte aussi les interlocuteurs :
    /// un passage du micro presque identique à ce que dit l'autre piste au même moment est retiré.
    public static func merge(mic: [Segment], system: [Segment]) -> [Segment] {
        let kept = mic.filter { segment in
            let words = tokens(segment.text)
            guard words.count >= 3 else { return true }
            let nearby = system.filter { $0.start < segment.end + 1.5 && $0.end > segment.start - 1.5 }
            var available: [String: Int] = [:]
            for word in nearby.flatMap({ tokens($0.text) }) { available[word, default: 0] += 1 }
            var common = 0
            for word in words where (available[word] ?? 0) > 0 {
                available[word]! -= 1
                common += 1
            }
            return Double(common) / Double(words.count) < 0.75
        }
        return (kept + system).sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }

    static func tokens(_ text: String) -> [String] {
        text.foldedForSearch.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}

public enum TranscriptText {
    /// Une ligne par segment, telle qu'envoyée au moteur de résumé.
    public static func lines(_ recording: Recording) -> [String] {
        recording.segments.map { segment in
            let who = recording.speakerName(segment.speakerID).map { "\($0) : " } ?? ""
            return (recording.isText ? "" : "[\(timestamp(segment.start))] ") + who + segment.text
        }
    }

    /// Découpe sans jamais perdre de texte ; une ligne trop longue est coupée entre deux mots si possible.
    public static func chunks(_ lines: [String], maxCharacters: Int) -> [String] {
        precondition(maxCharacters > 0)
        var pieces: [String] = []
        for line in lines {
            var rest = Substring(line)
            while rest.count > maxCharacters {
                let limit = rest.index(rest.startIndex, offsetBy: maxCharacters)
                let head = rest[..<limit]
                let cut = head.lastIndex(of: " ").flatMap { $0 > head.startIndex ? $0 : nil } ?? limit
                pieces.append(String(rest[..<cut]))
                rest = rest[cut...].drop { $0 == " " }
            }
            if !rest.isEmpty { pieces.append(String(rest)) }
        }
        var chunks: [String] = []
        var current = ""
        for piece in pieces {
            if !current.isEmpty && current.count + piece.count + 1 > maxCharacters {
                chunks.append(current)
                current = ""
            }
            current += current.isEmpty ? piece : "\n" + piece
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    public static func timestamp(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        return h > 0 ? "\(h):\(pad(m)):\(pad(s))" : "\(pad(m)):\(pad(s))"
    }

    static func pad(_ value: Int, _ width: Int = 2) -> String {
        let text = String(value)
        return String(repeating: "0", count: max(0, width - text.count)) + text
    }
}
