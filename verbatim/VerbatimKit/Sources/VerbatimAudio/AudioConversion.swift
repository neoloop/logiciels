#if canImport(AVFoundation)
import AVFoundation
import VerbatimCore

public enum AudioError: LocalizedError {
    case unsupportedFormat, empty
    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat: "Format audio non pris en charge."
        case .empty: "L'enregistrement ne contient aucun son."
        }
    }
}

public enum AudioConversion {
    public static var pcmFormat: AVAudioFormat {
        AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: PCM.sampleRate, channels: 1, interleaved: true)!
    }

    /// Convertit l'audio brut en AAC. Le fichier brut n'est pas modifié.
    /// - Returns: la durée en secondes.
    @discardableResult
    public static func encode(raw: URL, to target: URL) throws -> TimeInterval {
        try? FileManager.default.removeItem(at: target)
        let input = try FileHandle(forReadingFrom: raw)
        defer { try? input.close() }
        let output = try AVAudioFile(forWriting: target, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: PCM.sampleRate,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000,
        ], commonFormat: .pcmFormatInt16, interleaved: true)
        var total = 0
        while let data = try input.read(upToCount: 32_000 * PCM.bytesPerFrame), data.count >= PCM.bytesPerFrame {
            let frames = data.count / PCM.bytesPerFrame
            guard let buffer = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: AVAudioFrameCount(frames)),
                  let channel = buffer.int16ChannelData?[0] else { throw AudioError.unsupportedFormat }
            _ = data.withUnsafeBytes { memcpy(channel, $0.baseAddress!, frames * PCM.bytesPerFrame) }
            buffer.frameLength = AVAudioFrameCount(frames)
            try output.write(from: buffer)
            total += frames
        }
        guard total > 0 else { throw AudioError.empty }
        return Double(total) / PCM.sampleRate
    }

    public static func duration(of url: URL) throws -> TimeInterval {
        let file = try AVAudioFile(forReading: url)
        return Double(file.length) / file.processingFormat.sampleRate
    }
}

/// Convertit en continu des blocs de n'importe quel format vers le format brut commun.
public final class StreamConverter {
    private var converter: AVAudioConverter?

    public init() {}

    public func convert(_ buffer: AVAudioPCMBuffer) throws -> Data {
        guard buffer.frameLength > 0 else { return Data() }
        if converter == nil || converter!.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: AudioConversion.pcmFormat)
            converter?.downmix = buffer.format.channelCount > 1
        }
        guard let converter else { throw AudioError.unsupportedFormat }
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * PCM.sampleRate / buffer.format.sampleRate) + 1024
        guard let output = AVAudioPCMBuffer(pcmFormat: AudioConversion.pcmFormat, frameCapacity: capacity) else {
            throw AudioError.unsupportedFormat
        }
        var supplied = false
        var failure: NSError?
        let status = converter.convert(to: output, error: &failure) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        if status == .error { throw failure ?? AudioError.unsupportedFormat }
        guard output.frameLength > 0, let channel = output.int16ChannelData?[0] else { return Data() }
        return Data(bytes: channel, count: Int(output.frameLength) * PCM.bytesPerFrame)
    }

    /// Niveau sonore entre 0 et 1, pour l'affichage.
    public static func level(_ data: Data) -> Float {
        let peak = data.withUnsafeBytes { raw in
            raw.bindMemory(to: Int16.self).reduce(Int32(0)) { max($0, abs(Int32($1))) }
        }
        guard peak > 0 else { return 0 }
        return max(0, min(1, 1 + 20 * log10(Float(peak) / 32_768) / 50))
    }
}
#endif
