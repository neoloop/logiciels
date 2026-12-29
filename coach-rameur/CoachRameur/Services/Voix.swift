import AVFoundation

/// Conseils parlés. Baisse la musique le temps de la phrase, et parle même en mode silencieux.
final class Voix: NSObject, AVSpeechSynthesizerDelegate {
    private let synthese = AVSpeechSynthesizer()
    var active = true { didSet { if !active { taire() } } }

    override init() {
        super.init()
        synthese.delegate = self
    }

    func dire(_ texte: String) {
        guard active else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        try? s.setActive(true)
        if synthese.isSpeaking { synthese.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: texte)
        u.voice = AVSpeechSynthesisVoice(language: "fr-FR")
        synthese.speak(u)
    }

    func taire() { synthese.stopSpeaking(at: .immediate) }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { rendreLeSon() }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { rendreLeSon() }

    private func rendreLeSon() {
        DispatchQueue.main.async { [synthese] in
            guard !synthese.isSpeaking else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
