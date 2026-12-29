import Foundation

/// Un dossier par enregistrement : `recording.json`, les pistes audio et `Compte rendu.md`.
/// Le dossier racine peut se trouver dans iCloud Drive : lectures et écritures y sont coordonnées.
public struct RecordingStore: Sendable {
    public struct Listing: Sendable {
        public var recordings: [Recording] = []
        /// Dossiers dont le fichier est illisible ou pas encore téléchargé.
        public var unreadable: [String] = []
    }

    public static let metadataName = "recording.json"
    public static let markdownName = "Compte rendu.md"
    public let root: URL

    public init(root: URL) { self.root = root }

    public func folder(for recording: Recording) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        // UTC : le nom doit être le même sur tous les appareils, quel que soit leur fuseau.
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH.mm"
        let short = recording.id.uuidString.prefix(8).lowercased()
        return root.appendingPathComponent("\(formatter.string(from: recording.createdAt)) \(short)", isDirectory: true)
    }

    public func audioURL(_ track: AudioTrack, in recording: Recording) -> URL {
        folder(for: recording).appendingPathComponent(track.file)
    }

    public func save(_ recording: Recording) throws {
        let folder = folder(for: recording)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try CoordinatedFile.write(Self.encoder.encode(recording), to: folder.appendingPathComponent(Self.metadataName))
        try CoordinatedFile.write(Data(Exporter.markdown(recording).utf8), to: folder.appendingPathComponent(Self.markdownName))
    }

    public func addAudio(from source: URL, named name: String, to recording: Recording) throws {
        let folder = folder(for: recording)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(name)
        try CoordinatedFile.coordinateWriting(target) { url in
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            try FileManager.default.copyItem(at: source, to: url)
        }
    }

    public func delete(_ recording: Recording) throws {
        let folder = folder(for: recording)
        try CoordinatedFile.coordinateWriting(folder, deleting: true) { try FileManager.default.removeItem(at: $0) }
    }

    public func list() throws -> Listing {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var listing = Listing()
        let folders = try FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        for folder in folders where (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            let file = folder.appendingPathComponent(Self.metadataName)
            let placeholder = folder.appendingPathComponent(".\(Self.metadataName).icloud")
            guard FileManager.default.fileExists(atPath: file.path) else {
                if FileManager.default.fileExists(atPath: placeholder.path) {
                    Self.requestDownload(file)
                    listing.unreadable.append(folder.lastPathComponent)
                }
                continue
            }
            if Self.isWaitingForDownload(file) {
                Self.requestDownload(file)
                listing.unreadable.append(folder.lastPathComponent)
            } else if let recording = try? Self.decoder.decode(Recording.self, from: CoordinatedFile.read(file)) {
                listing.recordings.append(recording)
            } else {
                listing.unreadable.append(folder.lastPathComponent)
            }
        }
        listing.recordings.sort { $0.createdAt > $1.createdAt }
        return listing
    }

    // MARK: Fichiers

    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    #if canImport(Darwin)
    /// Lire un fichier pas encore téléchargé bloquerait toute la liste jusqu'à la fin du téléchargement.
    private static func isWaitingForDownload(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        return values?.isUbiquitousItem == true && values?.ubiquitousItemDownloadingStatus == .notDownloaded
    }

    private static func requestDownload(_ url: URL) {
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
    }
    #else
    private static func isWaitingForDownload(_ url: URL) -> Bool { false }
    private static func requestDownload(_ url: URL) {}
    #endif
}
