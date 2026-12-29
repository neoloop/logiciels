import Foundation

enum Etat: Equatable {
    case absent
    /// Une articulation n'est pas visible.
    case partiel(String)
    /// La personne n'est pas de profil.
    case face
    case ok
}

struct Resultat {
    var etat: Etat
    var coteGauche = true
    var mesure: Mesure?
    var coup: Coup?
}

/// Reçoit les postures une à une, repère les coups et les note.
final class Analyseur {
    private var fiabilite = (gauche: 0.0, droite: 0.0)
    private var gauche = true
    private var sens = 0.0
    private var jambes: [Double] = []

    private var F: [Mesure] = []
    private var direction = 0
    private var bas: Mesure?, haut: Mesure?
    private var prise: Mesure?, fin: Mesure?
    private var dernierT: Double?

    private func reinitialiser() {
        F = []; direction = 0; bas = nil; haut = nil; prise = nil; fin = nil; dernierT = nil
    }

    /// `t` en secondes, `aspect` = largeur / hauteur de l'image.
    func analyser(_ posture: Posture?, t: Double, aspect: Double) -> Resultat {
        guard let posture else { return Resultat(etat: .absent) }
        func moyenne(_ c: Cote) -> Double { c.tous.map(\.point.fiabilite).reduce(0, +) / 6 }
        fiabilite.gauche = fiabilite.gauche * 0.85 + moyenne(posture.gauche) * 0.15
        fiabilite.droite = fiabilite.droite * 0.85 + moyenne(posture.droite) * 0.15
        if gauche, fiabilite.droite > fiabilite.gauche + 0.1 { gauche = false }
        else if !gauche, fiabilite.gauche > fiabilite.droite + 0.1 { gauche = true }

        let cote = gauche ? posture.gauche : posture.droite
        let cadre = -0.02...1.02
        if let m = cote.tous.first(where: { $0.point.fiabilite < 0.25 || !cadre.contains($0.point.x) || !cadre.contains($0.point.y) }) {
            return Resultat(etat: .partiel(m.nom), coteGauche: gauche)
        }
        let c = cote.redresse(aspect)
        if min(posture.gauche.epaule.fiabilite, posture.droite.epaule.fiabilite) >= 0.25,
           abs(posture.gauche.epaule.x - posture.droite.epaule.x) * aspect > 0.65 * c.longueurBuste {
            return Resultat(etat: .face, coteGauche: gauche)
        }

        let ecart = (c.cheville.x - c.hanche.x) / max(c.longueurBuste, 1e-3)
        sens = sens == 0 ? ecart : sens * 0.97 + ecart * 0.03
        jambes.append(c.longueurJambe)
        if jambes.count > 90 { jambes.removeFirst() }
        let ref = max(jambes.sorted()[jambes.count / 2], 1e-3)
        let m = c.mesure(t: t, sens: sens >= 0 ? 1 : -1, jambe: ref)

        if let d = dernierT, t - d > 0.6 || t <= d { reinitialiser() }
        dernierT = t
        return Resultat(etat: .ok, coteGauche: gauche, mesure: m, coup: suivre(m))
    }

    private func index(_ m: Mesure) -> Int { F.lastIndex { $0.t <= m.t } ?? 0 }

    /// Le coup commence quand le siège repart, même si la poignée n'a pas encore bougé :
    /// sinon « le siège part avant la poignée » serait invisible.
    private func debut(_ bas: Mesure) -> Mesure {
        let f = F[...index(bas)].filter { bas.t - $0.t <= 0.5 }
        let min = f.map(\.siege).min() ?? bas.siege
        return f.last { $0.siege <= min + 0.01 } ?? bas
    }

    /// Un demi-tour de la poignée est confirmé quand elle repart de plus de `seuil` longueur de jambe.
    private func suivre(_ m: Mesure) -> Coup? {
        let seuil = 0.15
        F.append(m)
        if F.count > 1200 { reinitialiser(); return nil }
        guard let b = bas, let h = haut else { bas = m; haut = m; return nil }
        let b2 = m.poignee < b.poignee ? m : b, h2 = m.poignee > h.poignee ? m : h
        bas = b2; haut = h2

        if direction <= 0, m.poignee - b2.poignee > seuil {
            let nouvelle = debut(b2), i1 = index(nouvelle)
            var coup: Coup?
            if let avant = prise, let fin {
                let i0 = index(avant), iF = index(fin)
                let p = fin.t - avant.t, r = nouvelle.t - fin.t
                let amplitude = min(fin.poignee - avant.poignee, fin.poignee - nouvelle.poignee)
                // Écarte les petits gestes : régler la sangle, boire, attraper la poignée.
                if iF - i0 >= 4, i1 - iF >= 4, amplitude > 0.6, p > 0.3, r > 0.3, p + r < 8 {
                    let S = Array(F[i0...i1]), g = S.map(\.genou)
                    if g.max()! - g.min()! > 30 { coup = Coup(brut: S, iFin: iF - i0) }
                }
            }
            direction = 1; haut = m; prise = nouvelle; fin = nil
            F.removeFirst(i1)
            return coup
        }
        if direction >= 0, h2.poignee - m.poignee > seuil {
            direction = -1; fin = h2; bas = m
        }
        return nil
    }
}
