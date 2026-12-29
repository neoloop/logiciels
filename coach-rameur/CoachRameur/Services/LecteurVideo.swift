import AVFoundation
import CoreImage
import CoreTransferable
import UniformTypeIdentifiers

/// Vidéo choisie dans Photos, copiée le temps de l'analyse.
struct VideoChoisie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { recu in
            let copie = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(recu.file.pathExtension)
            try FileManager.default.copyItem(at: recu.file, to: copie)
            return VideoChoisie(url: copie)
        }
    }
}

struct ImageAnalysee {
    let posture: Posture?
    let t, aspect, progression: Double
    let image: CGImage?
}

enum LecteurVideo {
    /// Analyse la vidéo aussi vite que l'appareil le permet, à 30 images par seconde au plus.
    static func lire(_ url: URL, recevoir: @escaping @MainActor (ImageAnalysee) -> Void) async throws {
        let asset = AVURLAsset(url: url)
        let duree = try await asset.load(.duration).seconds
        let pistes = try await asset.loadTracks(withMediaType: .video)
        guard !pistes.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        let lecteur = try AVAssetReader(asset: asset)
        let sortie = AVAssetReaderVideoCompositionOutput(
            videoTracks: pistes,
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        // La composition remet l'image à l'endroit selon l'orientation du tournage.
        sortie.videoComposition = try await AVMutableVideoComposition.videoComposition(withPropertiesOf: asset)
        sortie.alwaysCopiesSampleData = false
        lecteur.add(sortie)
        guard lecteur.startReading() else { throw lecteur.error ?? CocoaError(.fileReadUnknown) }
        defer { lecteur.cancelReading() }

        let detecteur = Detecteur(), contexte = CIContext()
        var precedent = -1.0
        while let tampon = sortie.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let t = CMSampleBufferGetPresentationTimeStamp(tampon).seconds
            guard t - precedent >= 0.03, let px = CMSampleBufferGetImageBuffer(tampon) else { continue }
            precedent = t
            let resultat: ImageAnalysee = autoreleasepool {
                let l = Double(CVPixelBufferGetWidth(px)), h = Double(CVPixelBufferGetHeight(px))
                let e = min(1, 960 / max(l, h))
                let ci = CIImage(cvPixelBuffer: px).transformed(by: CGAffineTransform(scaleX: e, y: e))
                return ImageAnalysee(posture: detecteur.posture(dans: px), t: t, aspect: l / h,
                                     progression: duree > 0 ? min(1, t / duree) : 0,
                                     image: contexte.createCGImage(ci, from: ci.extent.integral))
            }
            await recevoir(resultat)
        }
        if lecteur.status == .failed { throw lecteur.error ?? CocoaError(.fileReadUnknown) }
    }
}
