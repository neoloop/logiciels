#if canImport(Speech)
import AVFoundation
import Speech
import VerbatimCore

public enum TranscriptionError: LocalizedError {
    case unavailable
    case unsupportedLanguage(String)
    public var errorDescription: String? {
        switch self {
        case .unavailable: "Cet appareil ne prend pas en charge la transcription locale."
        case .unsupportedLanguage(let id): "Langue non prise en charge par la transcription locale : \(id)."
        }
    }
}

/// Transcription par le modèle d'Apple, entièrement sur l'appareil.
public enum Transcriber {
    public static func supportedLocales() async -> [Locale] {
        await SpeechTranscriber.supportedLocales.sorted { $0.identifier < $1.identifier }
    }

    public static func transcribe(_ url: URL, localeID: String) async throws -> [TimedText] {
        guard SpeechTranscriber.isAvailable else { throw TranscriptionError.unavailable }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: localeID)) else {
            throw TranscriptionError.unsupportedLanguage(localeID)
        }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                            attributeOptions: [.audioTimeRange])
        // Le modèle de langue est téléchargé une seule fois, puis partagé par le système.
        if let installation = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await installation.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let file = try AVAudioFile(forReading: url)

        async let collected: [TimedText] = {
            var pieces: [TimedText] = []
            for try await result in transcriber.results {
                var last = result.range.start.seconds
                for run in result.text.runs {
                    let range = run.audioTimeRange
                    let start = range?.start.seconds ?? last
                    let end = range?.end.seconds ?? start
                    pieces.append(TimedText(String(result.text[run.range].characters), start, end))
                    last = end
                }
            }
            return pieces
        }()

        do {
            if let end = try await analyzer.analyzeSequence(from: file) {
                try await analyzer.finalizeAndFinish(through: end)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return try await collected
    }
}
#endif
