import Foundation

/// Écrit dans un coffre Obsidian : une note par réunion, et une liste de tâches commune.
public enum Obsidian {
    public static let tasksName = "Tâches de réunion.md"
    public static let meetingsFolder = "Réunions"

    public static func noteName(_ recording: Recording, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH.mm"
        // Ces caractères casseraient les liens [[...]].
        let title = Exporter.fileName(recording.title.filter { !"[]#^".contains($0) })
        return "\(formatter.string(from: recording.createdAt)) \(title)"
    }

    static func marker(_ recording: Recording) -> String { "%% verbatim:\(recording.id.uuidString) %%" }

    /// Ajoute les tâches de la réunion à la liste. Un nouvel envoi n'ajoute que les tâches absentes,
    /// et ne touche ni aux cases cochées ni au texte modifié dans Obsidian.
    public static func addingTasks(of recording: Recording, noteName: String, to existing: String) -> String {
        let items = recording.summary?.actions ?? []
        guard !items.isEmpty else { return existing }
        let marker = marker(recording)
        var lines = existing.isEmpty ? ["# Tâches de réunion"] : existing.components(separatedBy: "\n")
        while lines.last?.isEmpty == true { lines.removeLast() }

        if let start = lines.firstIndex(where: { $0.contains(marker) }) {
            let end = lines[(start + 1)...].firstIndex { $0.hasPrefix("## ") } ?? lines.count
            let missing = items.filter { item in !lines[start..<end].contains { $0.contains("^\(blockID(item))") } }
            var insertion = end
            while insertion > start + 1 && lines[insertion - 1].isEmpty { insertion -= 1 }
            lines.insert(contentsOf: missing.map(line), at: insertion)
        } else {
            lines += ["", "## [[\(noteName)]] \(marker)", ""] + items.map(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func line(_ item: ActionItem) -> String {
        let details = [item.owner, item.due].filter { !$0.isEmpty }.joined(separator: ", ")
        let task = item.task.split(whereSeparator: \.isNewline).joined(separator: " ")
        return "- [\(item.done ? "x" : " ")] \(task)" + (details.isEmpty ? "" : " (\(details))") + " ^\(blockID(item))"
    }

    private static func blockID(_ item: ActionItem) -> String { "t" + item.id.uuidString.prefix(8).lowercased() }

    /// - Returns: l'emplacement de la note de réunion.
    @discardableResult
    public static func send(_ recording: Recording, vault: URL) throws -> URL {
        let folder = vault.appendingPathComponent(meetingsFolder, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let marker = marker(recording)
        var name = noteName(recording)
        var note = folder.appendingPathComponent(name + ".md")
        // Même minute, même titre, autre réunion : ne pas écraser.
        if FileManager.default.fileExists(atPath: note.path),
           !(try CoordinatedFile.readText(note)).contains(marker) {
            name += " \(recording.id.uuidString.prefix(4).lowercased())"
            note = folder.appendingPathComponent(name + ".md")
        }
        try CoordinatedFile.write(Data((Exporter.markdown(recording) + "\n\(marker)\n").utf8), to: note)

        if recording.summary?.actions.isEmpty == false {
            let tasks = vault.appendingPathComponent(tasksName)
            let existing = FileManager.default.fileExists(atPath: tasks.path) ? try CoordinatedFile.readText(tasks) : ""
            try CoordinatedFile.write(Data(addingTasks(of: recording, noteName: name, to: existing).utf8), to: tasks)
        }
        return note
    }
}
