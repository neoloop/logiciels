import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Création d'une page OneNote par Microsoft Graph, avec connexion par code d'appareil.
public enum OneNote {
    static let scope = "https://graph.microsoft.com/Notes.Create offline_access"
    static let authority = "https://login.microsoftonline.com/common/oauth2/v2.0/"

    public struct DeviceCode: Decodable, Sendable {
        public let device_code: String
        public let user_code: String
        public let verification_uri: String
        public let expires_in: Double
        public let interval: Double?
    }

    public enum Poll: Equatable, Sendable {
        case waiting, slowDown
        case token(access: String, refresh: String?)
        case failed(String)
    }

    public static func deviceCodeRequest(clientID: String) -> URLRequest {
        form("devicecode", ["client_id": clientID, "scope": scope])
    }

    public static func tokenRequest(clientID: String, deviceCode: String) -> URLRequest {
        form("token", ["client_id": clientID, "device_code": deviceCode,
                       "grant_type": "urn:ietf:params:oauth:grant-type:device_code"])
    }

    public static func tokenRequest(clientID: String, refreshToken: String) -> URLRequest {
        form("token", ["client_id": clientID, "refresh_token": refreshToken, "scope": scope, "grant_type": "refresh_token"])
    }

    public static func poll(_ data: Data) -> Poll {
        struct Reply: Decodable { let access_token, refresh_token, error, error_description: String? }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return .failed("réponse illisible") }
        if let access = reply.access_token { return .token(access: access, refresh: reply.refresh_token) }
        switch reply.error {
        case "authorization_pending": return .waiting
        case "slow_down": return .slowDown
        default: return .failed(reply.error_description ?? reply.error ?? "réponse inattendue")
        }
    }

    /// La section « Verbatim » du bloc-notes par défaut est créée au premier envoi.
    public static func pageRequest(_ recording: Recording, token: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://graph.microsoft.com/v1.0/me/onenote/pages?sectionName=Verbatim")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("text/html; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(html(recording).utf8)
        return request
    }

    public static func html(_ recording: Recording) -> String {
        let created = ISO8601DateFormatter().string(from: recording.createdAt)
        var body = ""
        if let summary = recording.summary {
            if !summary.actions.isEmpty {
                body += "<h2>Actions</h2>" + summary.actions.map { item in
                    let details = [item.owner, item.due].filter { !$0.isEmpty }.joined(separator: ", ")
                    let text = item.task + (details.isEmpty ? "" : " (\(details))")
                    return "<p data-tag=\"\(item.done ? "to-do:completed" : "to-do")\">\(escape(text))</p>"
                }.joined()
            }
            body += "<h2>Résumé</h2><p>\(escape(summary.overview))</p>"
            for section in summary.sections where !section.bullets.isEmpty {
                body += "<h2>\(escape(section.heading))</h2><ul>"
                    + section.bullets.map { "<li>\(escape($0))</li>" }.joined() + "</ul>"
            }
        }
        if !recording.notes.isEmpty {
            body += "<h2>Notes</h2>" + recording.notes.split(whereSeparator: \.isNewline).map { "<p>\(escape(String($0)))</p>" }.joined()
        }
        return "<!DOCTYPE html><html><head><title>\(escape(recording.title))</title>"
            + "<meta name=\"created\" content=\"\(created)\" /></head><body>\(body)</body></html>"
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func form(_ path: String, _ fields: [String: String]) -> URLRequest {
        var allowed = CharacterSet(charactersIn: "-._~")
        allowed.insert(charactersIn: "a"..."z"); allowed.insert(charactersIn: "A"..."Z"); allowed.insert(charactersIn: "0"..."9")
        var request = URLRequest(url: URL(string: authority + path)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(fields.sorted { $0.key < $1.key }.map {
            "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&").utf8)
        return request
    }
}
