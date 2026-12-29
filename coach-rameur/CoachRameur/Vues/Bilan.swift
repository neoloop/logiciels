import Charts
import SwiftUI

struct Bilan: View {
    @ObservedObject var seance: Seance
    let fermer: () -> Void

    private var coups: [Coup] { seance.coups }

    /// Le défaut vu le plus souvent.
    private var principal: (texte: Texte, n: Int)? {
        var n: [String: (Conseil, Int)] = [:]
        for k in coups.flatMap(\.conseils) {
            let cle = "\(k.critere.rawValue)-\(k.tropHaut)"
            n[cle] = (k, (n[cle]?.1 ?? 0) + 1)
        }
        guard let m = n.values.max(by: { $0.1 < $1.1 }), m.1 >= 2 else { return nil }
        return (m.0.texte, m.1)
    }

    private var points: [(critere: Critere, note: Double)] {
        Critere.allCases.map { c in (c, coups.map { $0.notes[c]! }.reduce(0, +) / Double(coups.count)) }
            .sorted { $0.note < $1.note }
    }

    var body: some View {
        let p = principal
        let cadence = Int((coups.map(\.cadence).reduce(0, +) / Double(coups.count)).rounded())
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 24) {
                    Text("\(seance.scoreMoyen)").font(.titre(110)).accessibilityLabel("Note moyenne \(seance.scoreMoyen) sur 100")
                    VStack(alignment: .leading, spacing: 6) {
                        Text(p?.texte.long ?? "Geste régulier, aucun défaut qui se répète.").font(.title3.weight(.semibold))
                        Text((seance.source == .demo ? "Séance simulée. " : "")
                             + (p.map { "Vu sur \($0.n) coups sur \(coups.count). " } ?? "\(coups.count) coups. ")
                             + "Cadence moyenne : \(cadence) coups par minute.")
                            .foregroundStyle(Color.doux)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Fermer", action: fermer).buttonStyle(Bouton(fort: true)).frame(width: 130)
                }
                VStack(alignment: .leading) {
                    Text("Note de chaque coup").font(.titre(24))
                    Chart(Array(coups.enumerated()), id: \.offset) { i, c in
                        LineMark(x: .value("Coup", i + 1), y: .value("Note", c.score)).foregroundStyle(Color.encre)
                        if coups.count <= 60 {
                            PointMark(x: .value("Coup", i + 1), y: .value("Note", c.score))
                                .foregroundStyle(c.conseils.isEmpty ? Color.encre : Color.vif)
                        }
                    }
                    .chartYScale(domain: 0...100)
                    .chartXScale(domain: 1...max(2, coups.count))
                    .chartYAxis {
                        AxisMarks(values: [0, 50, 100]) { _ in
                            AxisGridLine().foregroundStyle(Color.ligne)
                            AxisValueLabel().foregroundStyle(Color.doux)
                        }
                    }
                    .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Color.doux) } }
                    .frame(height: 170)
                }
                HStack(alignment: .top, spacing: 40) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Point par point").font(.titre(24))
                        ForEach(points, id: \.critere) { x in
                            VStack(spacing: 4) {
                                HStack { Text(x.critere.nom); Spacer(); Text("\(Int(x.note.rounded()))").fontWeight(.bold).monospacedDigit() }
                                    .font(.subheadline)
                                GeometryReader { g in
                                    Capsule().fill(Color.ligne)
                                    Capsule().fill(x.note < 60 ? Color.vif : Color.doux).frame(width: g.size.width * x.note / 100)
                                }
                                .frame(height: 7)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Derniers coups").font(.titre(24))
                        Grid(horizontalSpacing: 16, verticalSpacing: 7) {
                            GridRow { Text("Coup"); Text("Poussée"); Text("Retour"); Text("Note") }.foregroundStyle(Color.doux)
                            ForEach(Array(coups.enumerated()).suffix(12).reversed(), id: \.offset) { i, c in
                                Divider().overlay(Color.ligne).gridCellUnsizedAxes(.horizontal)
                                GridRow { Text("\(i + 1)"); Text(duree(c.poussee)); Text(duree(c.retour)); Text("\(c.score)").fontWeight(.bold) }
                            }
                        }
                        .font(.subheadline).monospacedDigit().frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
    }

    private func duree(_ s: Double) -> String {
        s.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR"))) + " s"
    }
}
