import Foundation

enum Zone { case dos, bras, jambes }

struct Texte { let court: String, long: String }

enum Critere: String, CaseIterable, Codable {
    case sequence, liaison, bras, retour, prise, tibias, finition, jambes, rythme

    var nom: String {
        switch self {
        case .sequence: "Jambes avant le dos"
        case .liaison: "Siège et poignée ensemble"
        case .bras: "Bras tendus à la poussée"
        case .retour: "Bras avant les genoux au retour"
        case .prise: "Buste à l’avant"
        case .tibias: "Tibias à l’avant"
        case .finition: "Buste à l’arrière"
        case .jambes: "Jambes tendues à la fin"
        case .rythme: "Retour plus lent que la poussée"
        }
    }

    var poids: Double {
        switch self {
        case .sequence, .liaison: 2
        case .bras, .retour, .rythme: 1.5
        default: 1
        }
    }

    var zone: Zone? {
        switch self {
        case .sequence, .liaison, .prise, .finition: .dos
        case .bras, .retour: .bras
        case .tibias, .jambes: .jambes
        case .rythme: nil
        }
    }

    /// Conseil selon que la mesure est trop haute ou trop basse. `nil` : pas une faute.
    func texte(tropHaut: Bool) -> Texte? {
        switch (self, tropHaut) {
        case (.sequence, true): Texte(court: "Pousse avec les jambes d’abord", long: "Ton dos s’ouvre trop tôt. Garde le buste penché pendant que les jambes poussent.")
        case (.liaison, false): Texte(court: "Gaine le dos", long: "Le siège part avant la poignée. Gaine le ventre pour que les deux reculent ensemble.")
        case (.bras, true): Texte(court: "Garde les bras tendus", long: "Tu tires avec les bras trop tôt. Attends que les jambes soient presque tendues.")
        case (.retour, false): Texte(court: "Bras d’abord au retour", long: "Tes genoux remontent trop tôt. Tends les bras, penche le buste, puis plie les genoux.")
        case (.prise, false): Texte(court: "Penche-toi un peu plus devant", long: "À l’avant, bascule le bassin pour amener les épaules devant les hanches.")
        case (.prise, true): Texte(court: "Ne plonge pas devant", long: "À l’avant, tu te penches trop. Redresse le buste.")
        case (.tibias, false): Texte(court: "Avance un peu plus", long: "Va chercher plus loin devant, jusqu’à avoir les tibias presque verticaux.")
        case (.tibias, true): Texte(court: "Avance moins le siège", long: "Tes genoux dépassent tes chevilles. Arrête-toi quand les tibias sont verticaux.")
        case (.finition, false): Texte(court: "Penche-toi moins en arrière", long: "En fin de coup, tu te couches trop. Une légère inclinaison suffit.")
        case (.finition, true): Texte(court: "Ouvre le buste à la fin", long: "En fin de coup, bascule légèrement le buste vers l’arrière.")
        case (.jambes, false): Texte(court: "Pousse jusqu’au bout", long: "Tes jambes restent pliées. Pousse jusqu’à les tendre, sans verrouiller.")
        case (.rythme, false): Texte(court: "Ralentis le retour", long: "Tu reviens trop vite. Pousse fort, puis prends ton temps pour revenir.")
        default: nil
        }
    }
}

/// Note 100 entre `bas` et `haut`, puis baisse linéaire jusqu'à 0 en `min` et `max`.
struct Bareme {
    var min: Double = -.infinity, bas: Double = -.infinity
    var haut: Double = .infinity, max: Double = .infinity

    func note(_ v: Double) -> Double {
        if v < bas { return 100 * borne((v - min) / (bas - min), 0, 1) }
        if v > haut { return 100 * borne((max - v) / (max - haut), 0, 1) }
        return 100
    }
}

struct Conseil {
    let critere: Critere
    let tropHaut: Bool
    let gravite: Double
    var texte: Texte { critere.texte(tropHaut: tropHaut)! }
}

struct Coup {
    let score: Int
    let notes: [Critere: Double]
    let conseils: [Conseil]
    let poussee, retour, cadence: Double

    /// `brut` va d'une prise à la suivante ; `iFin` est la fin de la poussée.
    init(brut: [Mesure], iFin: Int) {
        let F = Coup.lisser(brut)
        let debut = F[0], fin = F[iFin], dernier = F[F.count - 1]
        poussee = fin.t - debut.t
        retour = dernier.t - fin.t
        cadence = 60 / (poussee + retour)

        let aller = F[...iFin], revenir = F[iFin...]
        let gMin = aller.map(\.genou).min()!, gMax = F.map(\.genou).max()!
        // Extension des jambes, de 0 (pliées) à 1 (tendues).
        func ext(_ m: Mesure) -> Double { (m.genou - gMin) / Swift.max(1, gMax - gMin) }
        let mi = aller.first { ext($0) >= 0.5 } ?? fin
        let plie = revenir.dropFirst().first { ext($0) <= 0.85 } ?? dernier
        let coudeTendu = aller.prefix((aller.count + 1) / 2).map(\.coude).max()!

        let mesures: [Critere: Double] = [
            .sequence: (debut.dos - mi.dos) / Swift.max(20, debut.dos - fin.dos),
            .liaison: (mi.poignee - debut.poignee) / Swift.max(0.05, mi.siege - debut.siege),
            .bras: coudeTendu - mi.coude,
            .retour: (plie.coude - fin.coude) / Swift.max(20, coudeTendu - fin.coude),
            .prise: debut.dos,
            .tibias: debut.tibia,
            .finition: fin.dos,
            .jambes: gMax,
            .rythme: retour / poussee,
        ]
        // À cadence élevée, le retour se rapproche naturellement de la durée de la poussée.
        let r = 1.5 - 0.5 * borne((cadence - 20) / 12, 0, 1)
        let baremes: [Critere: Bareme] = [
            .sequence: Bareme(haut: 0.4, max: 0.85),
            .liaison: Bareme(min: 0.3, bas: 0.75),
            .bras: Bareme(haut: 20, max: 60),
            .retour: Bareme(min: 0.2, bas: 0.7),
            .prise: Bareme(min: -5, bas: 12, haut: 38, max: 55),
            .tibias: Bareme(min: -50, bas: -25, haut: 8, max: 28),
            .finition: Bareme(min: -50, bas: -30, haut: -8, max: 8),
            .jambes: Bareme(min: 125, bas: 152),
            .rythme: Bareme(min: r - 0.8, bas: r),
        ]
        var notes: [Critere: Double] = [:], conseils: [Conseil] = [], somme = 0.0, poids = 0.0
        for c in Critere.allCases {
            let v = mesures[c]!, b = baremes[c]!, n = b.note(v)
            notes[c] = n; somme += n * c.poids; poids += c.poids
            if n < 60, c.texte(tropHaut: v > b.haut) != nil {
                conseils.append(Conseil(critere: c, tropHaut: v > b.haut, gravite: (100 - n) * c.poids))
            }
        }
        self.notes = notes
        self.conseils = conseils.sorted { $0.gravite > $1.gravite }
        // Le point le plus faible pèse 30 % : une grosse faute doit se voir dans la note.
        score = Int((0.7 * somme / poids + 0.3 * notes.values.min()!).rounded())
    }

    /// Médiane sur 3 images (retire les points aberrants), puis moyenne sur 3.
    private static func lisser(_ F: [Mesure]) -> [Mesure] {
        let champs: [WritableKeyPath<Mesure, Double>] = [\.genou, \.coude, \.dos, \.tibia, \.poignee, \.siege]
        var R = F
        for k in champs {
            let v = F.map { $0[keyPath: k] }, n = v.count
            guard n > 2 else { continue }
            var med = v
            for i in 1..<(n - 1) { med[i] = [v[i - 1], v[i], v[i + 1]].sorted()[1] }
            for i in 0..<n {
                let s = med[Swift.max(0, i - 1)...Swift.min(n - 1, i + 1)]
                R[i][keyPath: k] = s.reduce(0, +) / Double(s.count)
            }
        }
        return R
    }
}
