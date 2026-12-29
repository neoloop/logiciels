#if canImport(AVFoundation)
import AVFoundation
import Speech
import XCTest
import VerbatimCore
@testable import VerbatimAudio

final class AudioTests: XCTestCase {
    var temp: URL!
    override func setUpWithError() throws {
        temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: temp) }

    /// Le trajet complet : blocs 48 kHz stéréo -> brut -> AAC -> relecture.
    func testCaptureToAAC() throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let converter = StreamConverter()
        let raw = temp.appendingPathComponent("a.pcm")
        let writer = try PCMFileWriter(url: raw)
        var peak: Float = 0
        for block in 0..<100 {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 960)!
            buffer.frameLength = 960
            for channel in 0..<2 {
                for i in 0..<960 {
                    buffer.floatChannelData![channel][i] = 0.5 * sin(2 * .pi * 440 * Float(block * 960 + i) / 48_000)
                }
            }
            let data = try converter.convert(buffer)
            peak = max(peak, StreamConverter.level(data))
            try writer.append(data)
        }
        try writer.close()
        XCTAssertEqual(writer.duration, 2, accuracy: 0.05)
        XCTAssertGreaterThan(peak, 0.8)
        let aac = temp.appendingPathComponent("a.m4a")
        XCTAssertEqual(try AudioConversion.encode(raw: raw, to: aac), 2, accuracy: 0.05)
        XCTAssertEqual(try AudioConversion.duration(of: aac), 2, accuracy: 0.2)
    }

    func testEmptyRecordingIsRejected() throws {
        let raw = temp.appendingPathComponent("vide.pcm")
        try Data().write(to: raw)
        XCTAssertThrowsError(try AudioConversion.encode(raw: raw, to: temp.appendingPathComponent("vide.m4a")))
    }

    #if os(macOS)
    /// Vraie transcription en français d'une voix de synthèse. Ignoré si la machine n'a pas le modèle.
    func testFrenchTranscription() async throws {
        try XCTSkipUnless(SpeechTranscriber.isAvailable, "SpeechTranscriber indisponible sur cette machine")
        let audio = temp.appendingPathComponent("voix.aiff")
        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["-v", "Thomas", "-o", audio.path, "Bonjour à tous. La livraison du projet est prévue jeudi matin."]
        try say.run()
        say.waitUntilExit()
        try XCTSkipUnless(say.terminationStatus == 0 && FileManager.default.fileExists(atPath: audio.path), "Voix française absente")
        let pieces = try await Transcriber.transcribe(audio, localeID: "fr-FR")
        let segments = TranscriptBuilder.segments(from: pieces, speakerID: nil)
        print("TRANSCRIPTION :", segments)
        let text = segments.map(\.text).joined(separator: " ").lowercased()
        XCTAssertTrue(text.contains("livraison") && text.contains("jeudi"), text)
        XCTAssertGreaterThan(segments.last?.end ?? 0, 1)
    }
    #endif
}
#endif
