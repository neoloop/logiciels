import Foundation

/// Audio brut 16 kHz mono 16 bits, sans en-tête : lisible même si l'app s'arrête brutalement.
public enum PCM {
    public static let sampleRate = 16_000.0
    public static let bytesPerFrame = 2

    /// Silence à insérer pour que la piste reste alignée sur l'horloge commune.
    /// Les petits écarts (gigue de l'horloge) sont ignorés.
    public static func missingFrames(written: Int, targetTime: TimeInterval, tolerance: TimeInterval = 0.1) -> Int {
        let missing = Int((targetTime * sampleRate).rounded()) - written
        return missing > Int(tolerance * sampleRate) ? missing : 0
    }
}

public final class PCMFileWriter: @unchecked Sendable {
    private let handle: FileHandle
    private let lock = NSLock()
    private var frames = 0

    public init(url: URL) throws {
        try Data().write(to: url)
        handle = try FileHandle(forWritingTo: url)
    }

    public var writtenFrames: Int { lock.withLock { frames } }
    public var duration: TimeInterval { Double(writtenFrames) / PCM.sampleRate }

    /// - Parameter time: position attendue du bloc dans l'enregistrement, si elle est connue.
    public func append(_ data: Data, at time: TimeInterval? = nil) throws {
        try lock.withLock {
            if let time {
                var missing = PCM.missingFrames(written: frames, targetTime: time)
                while missing > 0 {
                    let block = min(missing, 160_000)
                    try handle.write(contentsOf: Data(count: block * PCM.bytesPerFrame))
                    frames += block
                    missing -= block
                }
            }
            try handle.write(contentsOf: data)
            frames += data.count / PCM.bytesPerFrame
        }
    }

    public func close() throws { try lock.withLock { try handle.close() } }
}

/// Enregistrement en cours, gardé en local jusqu'à sa copie réussie dans le dossier de l'utilisateur.
public struct Draft: Sendable {
    public static let metadataName = "draft.json"
    public var recording: Recording
    public let folder: URL

    public static func create(_ recording: Recording, in parent: URL) throws -> Draft {
        let folder = parent.appendingPathComponent(recording.id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try RecordingStore.encoder.encode(recording)
            .write(to: folder.appendingPathComponent(metadataName), options: .atomic)
        return Draft(recording: recording, folder: folder)
    }

    /// Enregistrements interrompus (plantage, batterie vide).
    public static func pending(in parent: URL) -> [Draft] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(metadataName)),
                  let recording = try? RecordingStore.decoder.decode(Recording.self, from: data) else { return nil }
            return Draft(recording: recording, folder: folder)
        }
    }

    public func rawURL(_ track: AudioTrack) -> URL {
        folder.appendingPathComponent(track.file).deletingPathExtension().appendingPathExtension("pcm")
    }

    public func remove() throws { try FileManager.default.removeItem(at: folder) }
}
