import SwiftUI

@main
struct CoachRameurApp: App {
    var body: some Scene {
        WindowGroup { Racine().preferredColorScheme(.dark).tint(.vif) }
    }
}

struct Racine: View {
    @State private var seance: Seance?
    @State private var avis: String?

    var body: some View {
        ZStack {
            Color.fond.ignoresSafeArea()
            if let seance {
                Deroulement(seance: seance) { avis = $0; self.seance = nil }
                    .id(ObjectIdentifier(seance))
            } else {
                Accueil(avis: avis) { avis = nil; seance = Seance(source: $0) }
            }
        }
        .foregroundStyle(Color.encre)
        .onAppear {
            // `-demo` : ouvre directement la démo (captures d'écran automatiques).
            if ProcessInfo.processInfo.arguments.contains("-demo") { seance = Seance(source: .demo) }
        }
    }
}

/// Séance en direct, puis bilan.
private struct Deroulement: View {
    @ObservedObject var seance: Seance
    let quitter: (String?) -> Void

    var body: some View {
        if seance.finie {
            if seance.coups.count >= 3 {
                Bilan(seance: seance) { quitter(nil) }
            } else {
                Color.clear.onAppear {
                    quitter(seance.probleme ?? (seance.coups.isEmpty
                        ? "Aucun coup détecté : vérifie que l’on te voit en entier et de profil."
                        : "Il faut au moins 3 coups complets pour un bilan."))
                }
            }
        } else {
            Direct(seance: seance)
        }
    }
}
