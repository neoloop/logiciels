import SwiftUI

extension Color {
    static let fond = Color(red: 0.039, green: 0.208, blue: 0.2)
    static let creux = Color(red: 0.024, green: 0.129, blue: 0.122)
    static let ligne = Color(red: 0.141, green: 0.322, blue: 0.306)
    static let encre = Color(red: 0.957, green: 0.945, blue: 0.902)
    static let doux = Color(red: 0.663, green: 0.812, blue: 0.784)
    static let vif = Color(red: 1, green: 0.467, blue: 0.341)
    static let surVif = Color(red: 0.165, green: 0.047, blue: 0.016)
}

extension Font {
    static func titre(_ taille: CGFloat) -> Font { .system(size: taille, weight: .bold).width(.condensed) }
}

struct Bouton: ButtonStyle {
    var fort = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(fort ? Color.surVif : Color.encre)
            .background(Capsule().fill(fort ? Color.vif : .clear))
            .overlay(Capsule().strokeBorder(fort ? Color.clear : Color.doux, lineWidth: 1.5))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
