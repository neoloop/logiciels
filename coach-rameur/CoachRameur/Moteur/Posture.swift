import Foundation

/// Point du corps dans l'image : x et y de 0 à 1, y vers le bas.
struct Point: Equatable {
    var x: Double
    var y: Double
    var fiabilite: Double = 1
}

/// Articulations d'un côté du corps.
struct Cote {
    var epaule, coude, poignet, hanche, genou, cheville: Point

    var tous: [(nom: String, point: Point)] {
        [("la cheville", cheville), ("la main", poignet), ("la hanche", hanche),
         ("le genou", genou), ("l’épaule", epaule), ("le coude", coude)]
    }
}

struct Posture {
    var gauche: Cote
    var droite: Cote
    var tete: Point
}

/// Mesures tirées d'une image, en degrés et en longueurs de jambe.
struct Mesure {
    var t: Double
    var genou, coude: Double
    /// Positif : buste penché vers les pieds. Négatif : vers l'arrière.
    var dos: Double
    /// 0 : tibia vertical. Positif : le genou dépasse la cheville.
    var tibia: Double
    /// Distance horizontale entre les chevilles et la poignée, puis le siège.
    var poignee, siege: Double
}

func borne(_ v: Double, _ a: Double, _ b: Double) -> Double { min(b, max(a, v)) }

private func dist(_ a: Point, _ b: Point) -> Double { hypot(a.x - b.x, a.y - b.y) }

private func angle(_ a: Point, _ b: Point, _ c: Point) -> Double {
    let ux = a.x - b.x, uy = a.y - b.y, vx = c.x - b.x, vy = c.y - b.y
    return abs(atan2(ux * vy - uy * vx, ux * vx + uy * vy)) * 180 / .pi
}

extension Cote {
    /// Corrige les proportions : `aspect` = largeur / hauteur de l'image.
    func redresse(_ aspect: Double) -> Cote {
        func r(_ p: Point) -> Point { Point(x: p.x * aspect, y: p.y, fiabilite: p.fiabilite) }
        return Cote(epaule: r(epaule), coude: r(coude), poignet: r(poignet),
                    hanche: r(hanche), genou: r(genou), cheville: r(cheville))
    }

    var longueurJambe: Double { dist(hanche, genou) + dist(genou, cheville) }
    var longueurBuste: Double { dist(epaule, hanche) }

    /// À appeler sur un côté redressé. `sens` vaut 1 si les pieds sont à droite de l'image, sinon -1.
    func mesure(t: Double, sens: Double, jambe: Double) -> Mesure {
        Mesure(
            t: t,
            genou: angle(hanche, genou, cheville),
            coude: angle(epaule, coude, poignet),
            dos: atan2((epaule.x - hanche.x) * sens, hanche.y - epaule.y) * 180 / .pi,
            tibia: atan2((genou.x - cheville.x) * sens, cheville.y - genou.y) * 180 / .pi,
            poignee: (cheville.x - poignet.x) * sens / jambe,
            siege: (cheville.x - hanche.x) * sens / jambe
        )
    }
}
