import Foundation

struct Message {
    let texte: Texte
    /// `nil` pour un encouragement.
    let critere: Critere?
}

/// Choisit quoi dire, et quand : un seul conseil à la fois, seulement s'il se répète.
final class Coach {
    private var recents: [Coup] = []
    private var numero = 0
    private var dernier = -9
    private var enCours: Critere?

    func ecouter(_ coup: Coup) -> Message? {
        numero += 1
        recents = (recents + [coup]).suffix(3)
        guard recents.count == 3 else { return nil }

        if let c = enCours, recents.allSatisfy({ $0.notes[c]! >= 75 }) {
            enCours = nil; dernier = numero
            return Message(texte: Texte(court: "C’est corrigé", long: "Très bien, c’est corrigé. Continue comme ça."), critere: nil)
        }
        guard numero - dernier >= 5 else { return nil }

        var cumul: [String: (conseil: Conseil, n: Int, total: Double)] = [:]
        for k in recents.flatMap(\.conseils) {
            let cle = "\(k.critere.rawValue)-\(k.tropHaut)", o = cumul[cle]
            cumul[cle] = (k, (o?.n ?? 0) + 1, (o?.total ?? 0) + k.gravite)
        }
        if let pire = cumul.values.filter({ $0.n >= 2 }).max(by: { $0.total < $1.total })?.conseil {
            // La deuxième fois, la version courte suffit.
            let t = pire.texte, redite = enCours == pire.critere
            enCours = pire.critere; dernier = numero
            return Message(texte: Texte(court: t.court, long: redite ? t.court : t.long), critere: pire.critere)
        }
        if numero - dernier >= 15, recents.allSatisfy({ $0.score >= 80 }) {
            dernier = numero
            return Message(texte: Texte(court: "Beau geste", long: "Beau geste, garde ce rythme."), critere: nil)
        }
        return nil
    }
}
