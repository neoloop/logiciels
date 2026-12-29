import CoreVideo
import Vision

/// Détection de posture par le framework Vision d'Apple, entièrement sur l'appareil.
final class Detecteur {
    private let requete = VNDetectHumanBodyPoseRequest()

    func posture(dans image: CVPixelBuffer) -> Posture? {
        let h = VNImageRequestHandler(cvPixelBuffer: image, orientation: .up)
        guard (try? h.perform([requete])) != nil, let resultats = requete.results else { return nil }
        // S'il y a plusieurs personnes, on garde la plus grande dans l'image.
        return resultats.compactMap { o -> (Posture, Double)? in
            guard let p = try? o.recognizedPoints(.all) else { return nil }
            let vus = p.values.filter { $0.confidence > 0.25 }
            guard vus.count >= 4 else { return nil }
            let xs = vus.map { Double($0.location.x) }, ys = vus.map { Double($0.location.y) }
            return (Self.convertir(p), (xs.max()! - xs.min()!) * (ys.max()! - ys.min()!))
        }.max { $0.1 < $1.1 }?.0
    }

    private static func convertir(_ p: [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint]) -> Posture {
        func pt(_ n: VNHumanBodyPoseObservation.JointName) -> Point {
            guard let q = p[n] else { return Point(x: 0, y: 0, fiabilite: 0) }
            // Vision place l'origine en bas à gauche.
            return Point(x: Double(q.location.x), y: 1 - Double(q.location.y), fiabilite: Double(q.confidence))
        }
        return Posture(
            gauche: Cote(epaule: pt(.leftShoulder), coude: pt(.leftElbow), poignet: pt(.leftWrist),
                         hanche: pt(.leftHip), genou: pt(.leftKnee), cheville: pt(.leftAnkle)),
            droite: Cote(epaule: pt(.rightShoulder), coude: pt(.rightElbow), poignet: pt(.rightWrist),
                         hanche: pt(.rightHip), genou: pt(.rightKnee), cheville: pt(.rightAnkle)),
            tete: pt(.nose))
    }
}
