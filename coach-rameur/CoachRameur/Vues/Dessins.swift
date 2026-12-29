import SwiftUI

private func trait(_ c: GraphicsContext, _ l: CGFloat, _ couleur: Color, _ pts: CGPoint...) {
    var p = Path(); p.addLines(pts)
    c.stroke(p, with: .color(couleur), style: StrokeStyle(lineWidth: l, lineCap: .round, lineJoin: .round))
}

/// Squelette détecté ; la partie du corps à corriger est mise en valeur.
struct Squelette: View {
    let posture: Posture
    let gauche: Bool
    let zone: Zone?

    var body: some View {
        Canvas { c, s in
            let k = gauche ? posture.gauche : posture.droite, e = s.height / 720
            func P(_ p: Point) -> CGPoint { CGPoint(x: p.x * s.width, y: p.y * s.height) }
            let os: [(Point, Point, Zone)] = [
                (k.epaule, k.coude, .bras), (k.coude, k.poignet, .bras), (k.epaule, k.hanche, .dos),
                (k.hanche, k.genou, .jambes), (k.genou, k.cheville, .jambes)]
            for (a, b, z) in os {
                trait(c, (z == zone ? 14 : 8) * e, z == zone ? .vif : .encre, P(a), P(b))
            }
            for (_, p) in k.tous {
                let o = P(p), r = 11 * e
                let rond = Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: 2 * r, height: 2 * r))
                c.fill(rond, with: .color(.creux)); c.stroke(rond, with: .color(.encre), lineWidth: 4 * e)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Rameur dessiné sur sa machine, en 16:9.
struct Rameur: View {
    let posture: Posture

    var body: some View {
        Canvas { ctx, s in
            var c = ctx
            c.scaleBy(x: s.width / 1280, y: s.height / 720)
            let k = posture.gauche
            func P(_ p: Point) -> CGPoint { CGPoint(x: p.x * 1280, y: p.y * 720) }
            func rond(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
            let sombre = Color(red: 0.016, green: 0.188, blue: 0.176), metal = Color(red: 0.56, green: 0.725, blue: 0.698)
            let peau = Color(red: 0.851, green: 0.608, blue: 0.471)

            c.fill(Path(CGRect(x: 0, y: 0, width: 1280, height: 720)), with: .color(Color(red: 0.051, green: 0.271, blue: 0.255)))
            c.fill(rond(845, 360, 288), with: .color(Color(red: 0.071, green: 0.337, blue: 0.314)))
            c.fill(Path(CGRect(x: 0, y: 670, width: 1280, height: 50)), with: .color(.creux))

            let han = P(k.hanche), gen = P(k.genou), che = P(k.cheville), ep = P(k.epaule), cou = P(k.coude), poi = P(k.poignet)
            let tete = P(posture.tete), rail = han.y + 48
            // Machine.
            trait(c, 12, sombre, CGPoint(x: 243, y: rail), CGPoint(x: 211, y: 670))
            trait(c, 12, sombre, CGPoint(x: 947, y: rail), CGPoint(x: 973, y: 670))
            trait(c, 16, metal, CGPoint(x: 192, y: rail), CGPoint(x: 973, y: rail))
            c.fill(rond(1050, 518, 108), with: .color(sombre))
            c.stroke(rond(1050, 518, 84), with: .color(metal), lineWidth: 6)
            trait(c, 4, .encre, poi, CGPoint(x: 1024, y: 432))
            trait(c, 18, sombre, CGPoint(x: han.x - 30, y: rail - 16), CGPoint(x: han.x + 30, y: rail - 16))
            let pointe = CGPoint(x: che.x + 62, y: che.y - 22)
            trait(c, 18, metal, CGPoint(x: che.x - 22, y: che.y + 27), CGPoint(x: pointe.x + 12, y: pointe.y - 26))
            // Corps.
            trait(c, 46, Color(red: 0.106, green: 0.435, blue: 0.525), han, gen)
            trait(c, 34, peau, gen, che)
            trait(c, 24, .encre, che, pointe)
            trait(c, 66, .vif, CGPoint(x: han.x, y: han.y - 8), CGPoint(x: ep.x, y: ep.y + 14))
            trait(c, 24, peau, ep, CGPoint(x: tete.x - 6, y: tete.y + 20))
            c.fill(Path(ellipseIn: CGRect(x: tete.x - 35, y: tete.y - 42, width: 70, height: 84)), with: .color(peau))
            var cheveux = Path()
            cheveux.addArc(center: CGPoint(x: tete.x - 5, y: tete.y - 10), radius: 37, startAngle: .degrees(150), endAngle: .degrees(345), clockwise: false)
            c.fill(cheveux, with: .color(Color(red: 0.17, green: 0.09, blue: 0.07)))
            trait(c, 28, Color(red: 0.85, green: 0.365, blue: 0.25), ep, cou)
            trait(c, 21, peau, cou, poi)
            trait(c, 12, .creux, CGPoint(x: poi.x, y: poi.y - 14), CGPoint(x: poi.x, y: poi.y + 14))
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .accessibilityLabel("Rameur animé")
    }
}

/// Distance entre la poignée et les pieds sur dix secondes.
struct Courbe: View {
    let trace: [(t: Double, v: Double)]

    var body: some View {
        Canvas { c, s in
            guard trace.count > 1, let fin = trace.last?.t else { return }
            let pts = trace.map { CGPoint(x: s.width * (1 - (fin - $0.t) / 10), y: s.height - 4 - borne(($0.v + 0.1) / 2, 0, 1) * (s.height - 8)) }
            var p = Path(); p.addLines(pts)
            var aire = p
            aire.addLine(to: CGPoint(x: pts.last!.x, y: s.height)); aire.addLine(to: CGPoint(x: pts[0].x, y: s.height))
            c.fill(aire, with: .color(.doux.opacity(0.18)))
            c.stroke(p, with: .color(.doux), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
        }
        .accessibilityLabel("Mouvement de la poignée")
    }
}
