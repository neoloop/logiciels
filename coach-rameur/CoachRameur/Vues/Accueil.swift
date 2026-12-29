import PhotosUI
import SwiftUI

struct Accueil: View {
    let avis: String?
    let lancer: (Source) -> Void
    @State private var choix: PhotosPickerItem?
    @State private var chargement = false
    @State private var echec: String?
    @Environment(\.accessibilityReduceMotion) private var sansAnimation
    private let passees = Historique.lire()

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 28) {
                    TimelineView(.animation(paused: sansAnimation)) { ctx in
                        let t = ctx.date.timeIntervalSinceReferenceDate
                        Rameur(posture: Simulation().posture(sansAnimation ? 0.45 : t.truncatingRemainder(dividingBy: 2600)))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Coach rameur").font(.titre(40))
                        Text("Pose ton iPhone de profil et rame. Chaque coup est noté sur 100, et une voix te dit quoi corriger.")
                            .foregroundStyle(Color.doux).fixedSize(horizontal: false, vertical: true)
                        if let m = echec ?? avis {
                            Text(m).font(.callout.weight(.semibold)).foregroundStyle(Color.vif).fixedSize(horizontal: false, vertical: true)
                        }
                        Button("Démarrer") { lancer(.camera) }.buttonStyle(Bouton(fort: true))
                        HStack {
                            PhotosPicker(selection: $choix, matching: .videos) { Text(chargement ? "Chargement…" : "Vidéo") }
                                .disabled(chargement)
                            Button("Démo") { lancer(.demo) }
                        }
                        .buttonStyle(Bouton())
                    }
                    .frame(width: 290)
                }
                .padding(.vertical, 20)

                VStack(alignment: .leading, spacing: 16) {
                    Text("Installer le téléphone").font(.titre(26))
                    HStack(alignment: .top, spacing: 24) {
                        etape("De profil, à 2,5 ou 3 m", "L’iPhone regarde le côté du rameur, à la hauteur du siège.")
                        etape("Couché, bien droit", "On doit te voir de la tête aux pieds, bras et jambes tendus.")
                        etape("Volume monté", "Les conseils sont parlés. Ta musique baisse le temps d’une phrase.")
                    }
                    Text("Les images sont analysées sur ton iPhone et ne sont ni envoyées ni enregistrées. L’app ne voit pas la courbure du dos et ne remplace pas un entraîneur. Arrête-toi en cas de douleur.")
                        .font(.footnote).foregroundStyle(Color.doux)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 20)

                if !passees.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Dernières séances").font(.titre(26)).padding(.bottom, 8)
                        ForEach(passees.prefix(10)) { s in
                            HStack {
                                Text(s.date, format: .dateTime.weekday(.wide).day().month(.wide))
                                Spacer()
                                Text("\(s.coups) coups").foregroundStyle(Color.doux)
                                Text("\(s.score)").font(.titre(24)).frame(width: 50, alignment: .trailing)
                            }
                            .monospacedDigit().padding(.vertical, 8)
                            Divider().overlay(Color.ligne)
                        }
                    }
                    .padding(.vertical, 20)
                }
            }
            .padding(.horizontal, 20)
        }
        .environment(\.locale, Locale(identifier: "fr_FR"))
        .onChange(of: choix) { _, item in
            guard let item else { return }
            chargement = true; echec = nil
            Task {
                defer { chargement = false; choix = nil }
                if let v = try? await item.loadTransferable(type: VideoChoisie.self) { lancer(.video(v.url)) }
                else { echec = "Cette vidéo ne peut pas être ouverte." }
            }
        }
    }

    private func etape(_ titre: String, _ texte: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titre).font(.titre(20))
            Text(texte).font(.subheadline).foregroundStyle(Color.doux)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
