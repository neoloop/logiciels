import Foundation
import Observation
import Security

enum SummaryEngine: String, CaseIterable, Identifiable {
    case apple, claude, none
    var id: String { rawValue }
    var label: String {
        switch self {
        case .apple: "Apple Intelligence (sur l'appareil)"
        case .claude: "Claude (votre clé API)"
        case .none: "Aucun"
        }
    }
}

enum CallMode: String, CaseIterable, Identifiable {
    case off, ask, auto
    var id: String { rawValue }
    var label: String {
        switch self {
        case .off: "Ne rien faire"
        case .ask: "Me proposer d'enregistrer"
        case .auto: "Enregistrer automatiquement"
        }
    }
}

enum Keychain {
    enum Key: String { case claude = "claude-api-key", oneNote = "onenote-refresh-token" }

    static func read(_ key: Key) -> String? {
        var query = base(key)
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String?, for key: Key) {
        SecItemDelete(base(key) as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var item = base(key)
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    private static func base(_ key: Key) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "Verbatim",
         kSecAttrAccount as String: key.rawValue]
    }
}

/// Dossier choisi par l'utilisateur, retrouvé d'un lancement à l'autre.
struct FolderBookmark {
    let key: String

    func save(_ url: URL) throws {
        #if os(iOS)
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        #endif
        UserDefaults.standard.set(try url.bookmarkData(), forKey: key)
    }

    /// L'accès reste ouvert pendant toute la vie de l'app.
    func resolve() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { return nil }
        _ = url.startAccessingSecurityScopedResource()
        if stale { try? save(url) }
        return url
    }

    var isSet: Bool { UserDefaults.standard.data(forKey: key) != nil }
    func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

@MainActor @Observable
final class AppSettings {
    var localeID: String { didSet { save(localeID, "localeID") } }
    var engine: SummaryEngine { didSet { save(engine.rawValue, "engine") } }
    var callMode: CallMode { didSet { save(callMode.rawValue, "callMode") } }
    var claudeKey: String { didSet { Keychain.write(claudeKey, for: .claude) } }
    var oneNoteClientID: String { didSet { save(oneNoteClientID, "oneNoteClientID") } }
    private(set) var libraryURL: URL
    private(set) var vaultURL: URL?
    private(set) var libraryIsMissing = false

    static let libraryBookmark = FolderBookmark(key: "libraryFolder")
    static let vaultBookmark = FolderBookmark(key: "obsidianVault")
    static var localLibrary: URL { URL.documentsDirectory.appending(path: "Verbatim", directoryHint: .isDirectory) }

    let deviceID: String

    init() {
        let defaults = UserDefaults.standard
        localeID = defaults.string(forKey: "localeID") ?? "fr-FR"
        engine = SummaryEngine(rawValue: defaults.string(forKey: "engine") ?? "") ?? .apple
        callMode = CallMode(rawValue: defaults.string(forKey: "callMode") ?? "") ?? .ask
        claudeKey = Keychain.read(.claude) ?? ""
        oneNoteClientID = defaults.string(forKey: "oneNoteClientID") ?? ""
        let identifier = defaults.string(forKey: "deviceID") ?? UUID().uuidString
        defaults.set(identifier, forKey: "deviceID")
        deviceID = identifier
        let library = Self.libraryBookmark.resolve()
        libraryURL = library ?? Self.localLibrary
        libraryIsMissing = library == nil && Self.libraryBookmark.isSet
        vaultURL = Self.vaultBookmark.resolve()
    }

    func chooseLibrary(_ url: URL) throws {
        try Self.libraryBookmark.save(url)
        libraryURL = Self.libraryBookmark.resolve() ?? url
        libraryIsMissing = false
    }

    func chooseVault(_ url: URL) throws {
        try Self.vaultBookmark.save(url)
        vaultURL = Self.vaultBookmark.resolve() ?? url
    }

    private func save(_ value: String, _ key: String) { UserDefaults.standard.set(value, forKey: key) }
}
