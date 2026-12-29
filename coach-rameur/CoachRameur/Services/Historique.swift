import Foundation

struct SeancePassee: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let score, coups: Int
}

enum Historique {
    private static let cle = "seances"
    static func lire() -> [SeancePassee] {
        guard let d = UserDefaults.standard.data(forKey: cle) else { return [] }
        return (try? JSONDecoder().decode([SeancePassee].self, from: d)) ?? []
    }
    static func ajouter(_ s: SeancePassee) {
        let l = Array(([s] + lire()).prefix(100))
        if let d = try? JSONEncoder().encode(l) { UserDefaults.standard.set(d, forKey: cle) }
    }
}
