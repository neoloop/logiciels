import XCTest
@testable import Moteur

final class MoteurTests: XCTestCase {
    private func ramer(_ s: Simulation = Simulation(), duree: Double = 25, ips: Double = 30,
                       aspect: Double = 16 / 9, sens: Double = 1, bruit: Double = 0,
                       coupure: ClosedRange<Double>? = nil) -> [Coup] {
        let a = Analyseur()
        return (0..<Int(duree * ips)).compactMap { i in
            let t = Double(i) / ips
            if coupure?.contains(t) == true { return nil }
            let r = a.analyser(s.posture(t, aspect: aspect, sens: sens, bruit: bruit), t: t, aspect: aspect)
            XCTAssertEqual(r.etat, .ok)
            return r.coup
        }
    }
    private func moyenne(_ c: [Coup], _ f: (Coup) -> Double) -> Double { c.map(f).reduce(0, +) / Double(c.count) }

    func testBonGeste() {
        let c = ramer()
        XCTAssertTrue((7...9).contains(c.count), "\(c.count) coups")
        XCTAssertEqual(moyenne(c, \.cadence), 60 / 2.6, accuracy: 1)
        XCTAssertEqual(moyenne(c, \.poussee), 0.9, accuracy: 0.12)
        XCTAssertGreaterThanOrEqual(moyenne(c) { Double($0.score) }, 90)
        XCTAssertTrue(c.allSatisfy(\.conseils.isEmpty))
    }

    func testChaqueFauteEstReconnue() {
        for k in Critere.allCases {
            let c = ramer(.faute(k))
            XCTAssertGreaterThanOrEqual(c.count, 5, "\(k)")
            for x in c { XCTAssertEqual(x.conseils.first?.critere, k, "\(k) : \(x.notes)") }
            XCTAssertLessThan(moyenne(c) { Double($0.score) }, 82, "\(k)")
        }
    }

    func testAutresCadrages() {
        for c in [ramer(sens: -1), ramer(aspect: 1.1), ramer(ips: 15, bruit: 0.008)] {
            XCTAssertGreaterThanOrEqual(c.count, 7)
            XCTAssertGreaterThanOrEqual(moyenne(c) { Double($0.score) }, 85)
        }
    }

    func testPetitsGestesIgnores() {
        var s = Simulation(); s.siegeMin = 0.8; s.dosAvant = 0; s.dosArriere = 0
        XCTAssertTrue(ramer(s).isEmpty)
    }

    func testCoupureSansFauxCoup() {
        let c = ramer(duree: 30, coupure: 10...14)
        XCTAssertGreaterThanOrEqual(c.count, 6)
        XCTAssertTrue(c.allSatisfy { abs($0.cadence - 23) < 2 })
    }

    func testCadrage() {
        var p = Simulation().posture(0)
        p.gauche.cheville.fiabilite = 0; p.droite.cheville.fiabilite = 0
        XCTAssertEqual(Analyseur().analyser(p, t: 0, aspect: 16 / 9).etat, .partiel("la cheville"))
        XCTAssertEqual(Analyseur().analyser(nil, t: 0, aspect: 16 / 9).etat, .absent)
        var f = Simulation().posture(0)
        f.droite.epaule.x = f.gauche.epaule.x + 0.2
        XCTAssertEqual(Analyseur().analyser(f, t: 0, aspect: 16 / 9).etat, .face)
    }

    func testCoachDiscretPuisFelicite() {
        let mauvais = ramer(.faute(.bras), duree: 60), bons = ramer(duree: 40), coach = Coach()
        let dits = mauvais.compactMap(coach.ecouter)
        XCTAssertGreaterThanOrEqual(dits.count, 2)
        XCTAssertLessThanOrEqual(dits.count, mauvais.count / 5 + 2)
        XCTAssertTrue(dits.allSatisfy { $0.critere == .bras })
        let suite = bons.compactMap(coach.ecouter)
        XCTAssertFalse(suite.isEmpty)
        XCTAssertNil(suite.first?.critere)
    }
}
