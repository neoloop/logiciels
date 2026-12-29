import Foundation

/// Accès aux fichiers coordonné avec iCloud Drive et les autres apps.
enum CoordinatedFile {
    static func readText(_ url: URL) throws -> String {
        guard let text = String(data: try read(url), encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        return text
    }

    static func write(_ data: Data, to url: URL) throws {
        try coordinateWriting(url) { try data.write(to: $0, options: .atomic) }
    }

    #if canImport(Darwin)
    static func read(_ url: URL) throws -> Data {
        var coordination: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordination) { actual in
            result = Result { try Data(contentsOf: actual) }
        }
        if let coordination { throw coordination }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }

    static func coordinateWriting(_ url: URL, deleting: Bool = false, _ body: (URL) throws -> Void) throws {
        var coordination: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: deleting ? .forDeleting : .forReplacing,
                                       error: &coordination) { actual in
            result = Result { try body(actual) }
        }
        if let coordination { throw coordination }
        guard let result else { throw CocoaError(.fileWriteUnknown) }
        try result.get()
    }
    #else
    static func read(_ url: URL) throws -> Data { try Data(contentsOf: url) }
    static func coordinateWriting(_ url: URL, deleting: Bool = false, _ body: (URL) throws -> Void) throws { try body(url) }
    #endif
}
