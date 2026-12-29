import AVFoundation
import SwiftUI
import VerbatimCore

/// Lit ensemble les pistes d'un enregistrement (micro et interlocuteurs).
@MainActor @Observable
final class Player {
    private(set) var isPlaying = false
    private(set) var isReady = false
    var time: TimeInterval = 0
    var rate: Float = 1 { didSet { if isPlaying { player.rate = rate } } }
    private let player = AVPlayer()
    private var ticker: Task<Void, Never>?

    func load(_ urls: [URL]) async {
        let composition = AVMutableComposition()
        for url in urls {
            let asset = AVURLAsset(url: url)
            guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
                  let duration = try? await asset.load(.duration),
                  let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { continue }
            try? target.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: track, at: .zero)
        }
        guard !Task.isCancelled, !composition.tracks.isEmpty else { return }
        let item = AVPlayerItem(asset: composition)
        item.audioTimePitchAlgorithm = .timeDomain
        player.replaceCurrentItem(with: item)
        isReady = true
    }

    func toggle() { if isPlaying { pause() } else { start() } }

    func play(from time: TimeInterval) {
        seek(time)
        start()
    }

    func seek(_ target: TimeInterval) {
        time = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func pause() {
        player.pause()
        isPlaying = false
        ticker?.cancel()
    }

    func stop() { pause() }

    private func start() {
        guard isReady, let item = player.currentItem else { return }
        #if os(iOS)
        // Pendant un enregistrement, la session audio est déjà réglée : ne pas la changer.
        if !AppModel.shared.isBusy {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        #endif
        if time >= item.duration.seconds - 0.2 { seek(0) }
        player.rate = rate
        isPlaying = true
        ticker?.cancel()
        ticker = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            while let self, !Task.isCancelled {
                time = player.currentTime().seconds
                if player.timeControlStatus == .paused { isPlaying = false; return }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }
}

struct PlayerBar: View {
    @Bindable var player: Player
    let duration: TimeInterval

    var body: some View {
        HStack(spacing: 14) {
            Button(player.isPlaying ? "Pause" : "Lecture", systemImage: player.isPlaying ? "pause.fill" : "play.fill") { player.toggle() }
                .labelStyle(.iconOnly).font(.title2)
            Text(TranscriptText.timestamp(player.time)).monospacedDigit()
            Slider(value: Binding(get: { min(player.time, max(duration, 1)) }, set: { player.seek($0) }), in: 0...max(duration, 1))
                .accessibilityLabel("Position de lecture")
            Text(TranscriptText.timestamp(duration)).monospacedDigit().foregroundStyle(.secondary)
            Menu("\(player.rate.formatted())×") {
                ForEach([1, 1.25, 1.5, 2] as [Float], id: \.self) { rate in
                    Button("\(rate.formatted())×") { player.rate = rate }
                }
            }
            .fixedSize()
        }
        .font(.subheadline)
        .buttonStyle(.plain)
        .disabled(!player.isReady)
        .padding(.horizontal).padding(.vertical, 10)
        .background(.bar)
    }
}
