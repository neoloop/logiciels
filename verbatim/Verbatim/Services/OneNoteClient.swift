import Foundation
import Observation
import VerbatimCore

enum OneNoteError: LocalizedError {
    case notConfigured, expired
    case failed(String)
    var errorDescription: String? {
        switch self {
        case .notConfigured: "Connectez d'abord OneNote dans les réglages."
        case .expired: "La connexion à OneNote a expiré. Reconnectez-vous dans les réglages."
        case .failed(let message): "OneNote : \(message)"
        }
    }
}

@MainActor @Observable
final class OneNoteClient {
    private(set) var isConnected = Keychain.read(.oneNote) != nil
    private(set) var pendingCode: OneNote.DeviceCode?
    private var login: Task<Void, Never>?
    var loginError: String?

    func connect(clientID: String) {
        login?.cancel()
        loginError = nil
        login = Task {
            do {
                let (data, _) = try await URLSession.shared.data(for: OneNote.deviceCodeRequest(clientID: clientID))
                guard let code = try? JSONDecoder().decode(OneNote.DeviceCode.self, from: data) else {
                    if case .failed(let message) = OneNote.poll(data) { throw OneNoteError.failed(message) }
                    throw OneNoteError.failed("réponse inattendue")
                }
                pendingCode = code
                try await waitForApproval(code, clientID: clientID)
            } catch is CancellationError {
            } catch { loginError = error.localizedDescription }
            if !Task.isCancelled { pendingCode = nil }
        }
    }

    private func waitForApproval(_ code: OneNote.DeviceCode, clientID: String) async throws {
        var interval = code.interval ?? 5
        let deadline = Date().addingTimeInterval(code.expires_in)
        while Date() < deadline {
            try await Task.sleep(for: .seconds(interval))
            // Une coupure réseau passagère (retour depuis le navigateur) n'annule pas la connexion.
            guard let (data, _) = try? await URLSession.shared.data(
                for: OneNote.tokenRequest(clientID: clientID, deviceCode: code.device_code)) else { continue }
            switch OneNote.poll(data) {
            case .waiting: continue
            case .slowDown: interval += 5
            case .token(_, let refresh):
                Keychain.write(refresh, for: .oneNote)
                isConnected = refresh != nil
                return
            case .failed(let message): throw OneNoteError.failed(message)
            }
        }
        throw OneNoteError.failed("le code a expiré")
    }

    func disconnect() {
        login?.cancel()
        pendingCode = nil
        Keychain.write(nil, for: .oneNote)
        isConnected = false
    }

    func send(_ recording: Recording, clientID: String) async throws {
        guard let refresh = Keychain.read(.oneNote), !clientID.isEmpty else { throw OneNoteError.notConfigured }
        let (data, _) = try await URLSession.shared.data(for: OneNote.tokenRequest(clientID: clientID, refreshToken: refresh))
        guard case .token(let access, let renewed) = OneNote.poll(data) else { throw OneNoteError.expired }
        if let renewed { Keychain.write(renewed, for: .oneNote) }
        let (body, response) = try await URLSession.shared.data(for: OneNote.pageRequest(recording, token: access))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 201 else {
            struct Reply: Decodable { struct Detail: Decodable { let message: String }; let error: Detail }
            throw OneNoteError.failed((try? JSONDecoder().decode(Reply.self, from: body))?.error.message ?? "erreur \(status)")
        }
    }
}
