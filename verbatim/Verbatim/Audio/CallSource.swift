#if os(macOS)
import AVFoundation
import ScreenCaptureKit
import VerbatimAudio

/// Appel sur Mac : le micro et le son des autres apps, sur deux pistes alignées.
final class CallSource: NSObject, CaptureSource, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let microphone: TrackSink
    private let system: TrackSink
    private let onFailure: @Sendable (Error) -> Void
    private let queue = DispatchQueue(label: "verbatim.appel")
    private var stream: SCStream?
    // Accès uniquement depuis `queue`.
    private var origin: CMTime?
    private var isPaused = false
    private var pausedAt: CMTime?
    private var pausedTotal = CMTime.zero

    init(microphone: TrackSink, system: TrackSink, onFailure: @escaping @Sendable (Error) -> Void) {
        self.microphone = microphone
        self.system = system
        self.onFailure = onFailure
    }

    func start() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw CaptureError.microphoneDenied }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first else { throw CaptureError.noInput }
        let configuration = SCStreamConfiguration()
        configuration.capturesAudio = true
        configuration.captureMicrophone = true
        configuration.excludesCurrentProcessAudio = true
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        // L'image n'est ni lue ni gardée : taille et cadence minimales.
        configuration.width = 2
        configuration.height = 2
        configuration.minimumFrameInterval = CMTime(value: 60, timescale: 1)
        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }

    func pause() { queue.sync { isPaused = true } }
    func resume() throws { queue.sync { isPaused = false } }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
        queue.sync {}
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio || type == .microphone, sample.isValid, sample.numSamples > 0 else { return }
        let time = sample.presentationTimeStamp
        if isPaused {
            if pausedAt == nil { pausedAt = time }
            return
        }
        if let start = pausedAt {
            pausedTotal = pausedTotal + (time - start)
            pausedAt = nil
        }
        if origin == nil { origin = time }
        let position = (time - origin! - pausedTotal).seconds
        guard let buffer = Self.buffer(from: sample) else { return }
        (type == .audio ? system : microphone).append(buffer, at: position)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { onFailure(error) }

    private static func buffer(from sample: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let description = sample.formatDescription else { return nil }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let frames = AVAudioFrameCount(sample.numSamples)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sample, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList)
        return status == noErr ? buffer : nil
    }
}
#endif
