import AVFoundation

/// Caméra : affiche l'aperçu, détecte la posture sur chaque image et la transmet.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let apercu = AVCaptureVideoPreviewLayer()
    /// Appelé sur le fil principal : posture, temps en secondes, largeur / hauteur.
    var surPosture: ((Posture?, Double, Double) -> Void)?
    /// Appelé sur le fil principal quand l'objectif change.
    var surObjectif: ((AVCaptureDevice) -> Void)?

    private let session = AVCaptureSession()
    private let sortie = AVCaptureVideoDataOutput()
    private let file = DispatchQueue(label: "camera", qos: .userInitiated)
    private let detecteur = Detecteur()
    private var objectifs: [AVCaptureDevice] = []
    private var indice = 0
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var observations: [NSKeyValueObservation] = []

    override init() {
        super.init()
        session.automaticallyConfiguresApplicationAudioSession = false
        apercu.session = session
        apercu.videoGravity = .resizeAspect
        sortie.alwaysDiscardsLateVideoFrames = true
        sortie.setSampleBufferDelegate(self, queue: file)
        // Avant d'abord (on se voit), puis arrière, puis ultra grand-angle si l'on manque de recul.
        let choix: [(AVCaptureDevice.DeviceType, AVCaptureDevice.Position)] = [
            (.builtInWideAngleCamera, .front), (.builtInWideAngleCamera, .back), (.builtInUltraWideCamera, .back)]
        objectifs = choix.compactMap { AVCaptureDevice.default($0.0, for: .video, position: $0.1) }
    }

    var plusieursObjectifs: Bool { objectifs.count > 1 }

    /// Renvoie faux si aucune caméra n'est utilisable.
    func demarrer() -> Bool {
        guard !objectifs.isEmpty else { return false }
        brancher()
        return true
    }

    func changer() {
        guard plusieursObjectifs else { return }
        indice = (indice + 1) % objectifs.count
        brancher()
    }

    func arreter() {
        surPosture = nil; surObjectif = nil; observations = []
        file.async { [session] in session.stopRunning() }
    }

    private func brancher() {
        let appareil = objectifs[indice]
        file.async { [weak self] in
            guard let self, let entree = try? AVCaptureDeviceInput(device: appareil) else { return }
            session.beginConfiguration()
            session.inputs.forEach(session.removeInput)
            session.sessionPreset = .high
            if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
            if session.canAddInput(entree) { session.addInput(entree) }
            if session.outputs.isEmpty, session.canAddOutput(sortie) { session.addOutput(sortie) }
            // L'analyse travaille sur l'image non inversée ; seul l'affichage est en miroir.
            if let c = sortie.connection(with: .video), c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = false
            }
            session.commitConfiguration()
            if !session.isRunning { session.startRunning() }
            DispatchQueue.main.async {
                self.suivreRotation(appareil)
                self.surObjectif?(appareil)
            }
        }
    }

    /// Garde l'horizon droit, quel que soit le côté où l'iPhone est couché.
    private func suivreRotation(_ appareil: AVCaptureDevice) {
        let r = AVCaptureDevice.RotationCoordinator(device: appareil, previewLayer: apercu)
        rotation = r
        observations = [
            r.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] r, _ in
                let a = r.videoRotationAngleForHorizonLevelPreview
                DispatchQueue.main.async {
                    if let c = self?.apercu.connection, c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
                }
            },
            r.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) { [weak self] r, _ in
                let a = r.videoRotationAngleForHorizonLevelCapture
                self?.file.async {
                    if let c = self?.sortie.connection(with: .video), c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
                }
            },
        ]
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput tampon: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let image = CMSampleBufferGetImageBuffer(tampon) else { return }
        let t = CMSampleBufferGetPresentationTimeStamp(tampon).seconds
        let aspect = Double(CVPixelBufferGetWidth(image)) / Double(CVPixelBufferGetHeight(image))
        let p = detecteur.posture(dans: image)
        DispatchQueue.main.async { [weak self] in self?.surPosture?(p, t, aspect) }
    }
}
