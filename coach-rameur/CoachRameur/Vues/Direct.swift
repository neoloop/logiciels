import AVFoundation
import SwiftUI

struct Direct: View {
    @ObservedObject var seance: Seance
    @Environment(\.scenePhase) private var phase

    var body: some View {
        HStack(spacing: 0) {
            scene
            panneau.frame(width: 250)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { seance.demarrer() }
        .onChange(of: phase) { _, p in if p == .background { seance.terminer() } }
    }

    private var scene: some View {
        ZStack {
            Color.creux.ignoresSafeArea()
            ZStack {
                switch seance.source {
                case .camera: if let c = seance.camera { Apercu(camera: c) }
                case .video: if let i = seance.image { Image(decorative: i, scale: 1).resizable() }
                case .demo: if let p = seance.posture { Rameur(posture: p) }
                }
                if let p = seance.posture {
                    Squelette(posture: p, gauche: seance.coteGauche, zone: seance.critere?.zone)
                        .scaleEffect(x: seance.miroir ? -1 : 1)
                }
            }
            .aspectRatio(seance.aspect, contentMode: .fit)
        }
        .overlay(alignment: .topLeading) {
            if let i = seance.info {
                Text(i).font(.subheadline).monospacedDigit()
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(Color.creux.opacity(0.85))).padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            if let m = seance.probleme ?? seance.consigne {
                let conseil = seance.critere != nil
                Text(m).font(.titre(34)).multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6).lineLimit(2)
                    .padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: .infinity)
                    .foregroundStyle(conseil ? Color.surVif : Color.fond)
                    .background(RoundedRectangle(cornerRadius: 16).fill(conseil ? Color.vif : Color.encre))
                    .padding(12)
            }
        }
    }

    private var panneau: some View {
        let c = seance.coups.last
        return VStack(alignment: .leading, spacing: 10) {
            chiffre(c.map { "\($0.score)" }, "note du coup", 92)
            HStack(alignment: .bottom) {
                chiffre(c.map { "\(Int($0.cadence.rounded()))" }, "coups/min", 40)
                chiffre(c.map { ($0.retour / $0.poussee).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR"))) }, "retour ÷ poussée", 40)
            }
            Courbe(trace: seance.trace).frame(minHeight: 24)
            if case .video = seance.source {} else {
                HStack(spacing: 8) {
                    Button { seance.voixActive.toggle() } label: { Image(systemName: seance.voixActive ? "speaker.wave.2.fill" : "speaker.slash.fill") }
                        .accessibilityLabel(seance.voixActive ? "Couper la voix" : "Activer la voix")
                    if let cam = seance.camera, cam.plusieursObjectifs {
                        Button { cam.changer() } label: { Image(systemName: "arrow.triangle.2.circlepath.camera.fill") }
                            .accessibilityLabel("Changer d’objectif")
                    }
                }
                .buttonStyle(Bouton())
            }
            Button("Terminer") { seance.terminer() }.buttonStyle(Bouton(fort: true))
        }
        .padding(.vertical, 12).padding(.leading, 16).padding(.trailing, 8)
    }

    private func chiffre(_ v: String?, _ nom: String, _ taille: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v ?? "–").font(.titre(taille)).monospacedDigit().lineLimit(1)
                .frame(height: taille * 0.95)
            Text(nom).font(.footnote).foregroundStyle(Color.doux).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Aperçu de la caméra.
private struct Apercu: UIViewRepresentable {
    let camera: Camera

    final class Vue: UIView {
        var couche: CALayer? {
            didSet { oldValue?.removeFromSuperlayer(); if let couche { layer.addSublayer(couche) } }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            couche?.frame = bounds
            CATransaction.commit()
        }
    }

    func makeUIView(context: Context) -> Vue { let v = Vue(); v.couche = camera.apercu; return v }
    func updateUIView(_ v: Vue, context: Context) {}
}
