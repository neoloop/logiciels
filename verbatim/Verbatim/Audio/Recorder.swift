import AVFoundation
import VerbatimAudio
import VerbatimCore

/// Reçoit les blocs audio d'une source, sur un fil quelconque, et les écrit sur disque.
final class TrackSink: @unchecked Sendable {
    private let writer: PCMFileWriter
    private let converter = StreamConverter()
    private let queue = DispatchQueue(label: "verbatim.piste")
    private var level: Float = 0
    private var failure: Error?

    init(url: URL) throws { writer = try PCMFileWriter(url: url) }

    /// Le bloc doit appartenir au récepteur : il est converti sur une autre file.
    func append(_ buffer: AVAudioPCMBuffer, at time: TimeInterval? = nil) {
        nonisolated(unsafe) let buffer = buffer
        queue.async { [self] in
            guard failure == nil else { return }
            do {
                let data = try converter.convert(buffer)
                level = StreamConverter.level(data)
                try writer.append(data, at: time)
            } catch { failure = error }
        }
    }

    var snapshot: (duration: TimeInterval, level: Float, failure: Error?) {
        queue.sync { (writer.duration, level, failure) }
    }

    func close() { queue.sync { try? writer.close() } }
}

protocol CaptureSource: AnyObject {
    func start() async throws
    func pause()
    func resume() throws
    func stop() async
}

enum CaptureError: LocalizedError {
    case microphoneDenied, noInput
    var errorDescription: String? {
        switch self {
        case .microphoneDenied: "L'accès au micro est refusé. Autorisez Verbatim dans les réglages du système."
        case .noInput: "Aucun micro disponible."
        }
    }
}

/// Micro seul : iPhone, et réunions en présentiel sur Mac.
final class MicrophoneSource: CaptureSource {
    private let sink: TrackSink
    private let engine = AVAudioEngine()
    private var observers: [NSObjectProtocol] = []
    private var isPaused = false
    private var isInterrupted = false

    init(sink: TrackSink) { self.sink = sink }

    func start() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw CaptureError.microphoneDenied }
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothHFP, .defaultToSpeaker])
        try session.setActive(true)
        observers.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            self?.interruption(note)
        })
        #endif
        // Casque branché ou débranché : le format change, le moteur s'arrête.
        observers.append(NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, !self.isPaused, !self.isInterrupted else { return }
            try? self.startEngine()
        })
        try startEngine()
    }

    private func startEngine() throws {
        engine.stop()
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CaptureError.noInput }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [sink] buffer, _ in
            // Le moteur réutilise son bloc : on en garde une copie.
            if let copy = buffer.ownedCopy() { sink.append(copy) }
        }
        engine.prepare()
        try engine.start()
    }

    func pause() { isPaused = true; engine.pause() }

    func resume() throws {
        #if os(iOS)
        try AVAudioSession.sharedInstance().setActive(true)
        #endif
        try startEngine()
        isPaused = false
        isInterrupted = false
    }

    func stop() async {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    #if os(iOS)
    /// Un appel téléphonique coupe le micro : on reprend dès qu'il se termine.
    private func interruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            isInterrupted = true
        case .ended:
            guard !isPaused else { isInterrupted = false; return }
            try? resume()
        @unknown default: break
        }
    }
    #endif
}

extension AVAudioPCMBuffer {
    func ownedCopy() -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength) else { return nil }
        copy.frameLength = frameLength
        let source = UnsafeMutableAudioBufferListPointer(mutableAudioBufferList)
        let target = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (from, to) in zip(source, target) {
            guard let from = from.mData.map({ ($0, from.mDataByteSize) }), let destination = to.mData else { return nil }
            memcpy(destination, from.0, Int(min(from.1, to.mDataByteSize)))
        }
        return copy
    }
}
