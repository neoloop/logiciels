import Foundation

/// Rameur de synthèse : sert à l'animation, à la démo et aux tests.
struct Simulation {
    var poussee = 0.9, retour = 1.7
    var dosAvant = 25.0, dosArriere = -20.0
    var siegeMin = 0.33, siegeMax = 0.835
    // Début et fin de chaque mouvement, en part de la poussée…
    var jambes = (0.0, 0.75), dos = (0.4, 0.9), bras = (0.62, 1.0)
    // … puis en part du retour.
    var rBras = (0.0, 0.3), rDos = (0.12, 0.45), rJambes = (0.33, 1.0)
    /// Bascule du buste vers l'avant quand le siège part seul (degrés).
    var glisse = 0.0

    var duree: Double { poussee + retour }

    static func faute(_ c: Critere) -> Simulation {
        var s = Simulation()
        switch c {
        case .sequence: s.dos = (0, 0.45)
        case .liaison: s.glisse = 32
        case .bras: s.bras = (0, 0.5)
        case .retour: s.rBras = (0.45, 0.95); s.rDos = (0.45, 0.95); s.rJambes = (0, 0.7)
        case .prise: s.dosAvant = -4
        case .tibias: s.siegeMin = 0.13
        case .finition: s.dosArriere = -48
        case .jambes: s.siegeMax = 0.72
        case .rythme: s.poussee = 1.3; s.retour = 0.9
        }
        return s
    }

    private static func pente(_ x: Double, _ b: (Double, Double)) -> Double {
        let v = borne((x - b.0) / (b.1 - b.0), 0, 1)
        return v * v * (3 - 2 * v)
    }

    private static func pli(_ e: Point, _ p: Point, _ a: Double, _ b: Double) -> [Point] {
        let d = min(hypot(p.x - e.x, p.y - e.y), a + b - 1e-4)
        let base = atan2(p.y - e.y, p.x - e.x), k = acos((a * a + d * d - b * b) / (2 * a * d))
        return [base + k, base - k].map { Point(x: e.x + a * cos($0), y: e.y + a * sin($0)) }
    }

    /// Posture à l'instant `t` en secondes. `sens` 1 : pieds à droite de l'image.
    func posture(_ t: Double, aspect: Double = 16 / 9, sens: Double = 1, bruit: Double = 0) -> Posture {
        let u = t.truncatingRemainder(dividingBy: duree)
        var j, d, b: Double, g = 0.0
        if u < poussee {
            let x = u / poussee
            j = Self.pente(x, jambes); d = Self.pente(x, dos); b = Self.pente(x, bras)
            g = glisse * Self.pente(x, (0, 0.35)) * (1 - Self.pente(x, (0.45, 0.9)))
        } else {
            let x = (u - poussee) / retour
            j = 1 - Self.pente(x, rJambes); d = 1 - Self.pente(x, rDos); b = 1 - Self.pente(x, rBras)
        }
        // En mètres, y vers le haut, cheville à l'origine, pieds vers +x.
        let che = Point(x: 0, y: 0)
        let han = Point(x: -(siegeMin + (siegeMax - siegeMin) * j), y: 0.13)
        let gen = Self.pli(che, han, 0.43, 0.43).max { $0.y < $1.y }!
        let a = (dosAvant + (dosArriere - dosAvant) * d + g) * .pi / 180
        let ep = Point(x: han.x + 0.5 * sin(a), y: han.y + 0.5 * cos(a))
        let portee = 0.55 - 0.3 * b
        let dy = max(-portee * 0.8, 0.36 + 0.03 * b - ep.y)
        let poi = Point(x: ep.x + (portee * portee - dy * dy).squareRoot(), y: ep.y + dy)
        let cou = Self.pli(ep, poi, 0.29, 0.27).min { $0.y < $1.y }!
        let tete = Point(x: ep.x + 0.27 * sin(a * 0.6) + 0.04, y: ep.y + 0.27 * cos(a * 0.6))

        func image(_ p: Point, _ decalage: Double, _ f: Double) -> Point {
            let e = 0.62, h = bruit / 2
            return Point(x: 0.5 + sens * (p.x + 0.52 + decalage) * e / aspect + Double.random(in: -h...h),
                         y: 0.86 - p.y * e + Double.random(in: -h...h), fiabilite: f)
        }
        func cote(_ dec: Double, _ f: Double) -> Cote {
            Cote(epaule: image(ep, dec, f), coude: image(cou, dec, f), poignet: image(poi, dec, f),
                 hanche: image(han, dec, f), genou: image(gen, dec, f), cheville: image(che, dec, f))
        }
        return Posture(gauche: cote(0, 0.9), droite: cote(0.02, 0.5), tete: image(tete, 0, 0.9))
    }
}
