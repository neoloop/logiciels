import SwiftUI
import UniformTypeIdentifiers
import VerbatimCore

struct MindMapTab: View {
    let recording: Recording
    @State private var zoom = 0.0
    @GestureState private var pinch = 1.0

    var body: some View {
        if let root = MindMap.build(recording) {
            GeometryReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    MindMapView(root: root, scale: min(2, max(0.4, zoom * pinch)), twoSided: proxy.size.width > 600)
                        .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
                }
                .defaultScrollAnchor(proxy.size.width > 600 ? .center : .leading)
                // Largeur approximative d'une carte complète : ajuster, sans devenir illisible.
                .onAppear { if zoom == 0 { zoom = min(1, max(0.65, proxy.size.width / 1100)) } }
            }
            .simultaneousGesture(MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { zoom = min(2, max(0.4, zoom * $0.magnification)) })
            .overlay(alignment: .topTrailing) {
                HStack {
                    Button("Réduire", systemImage: "minus.magnifyingglass") { zoom = max(0.4, zoom - 0.2) }
                    Button("Agrandir", systemImage: "plus.magnifyingglass") { zoom = min(2, zoom + 0.2) }
                    ShareLink(item: MindMapImage(root: root), preview: SharePreview("Carte mentale – \(recording.title)"))
                }
                .labelStyle(.iconOnly).buttonStyle(.bordered).padding(10)
            }
        } else {
            EmptyResult(recording: recording, title: "La carte apparaît avec le résumé")
        }
    }
}

struct MindMapImage: Transferable {
    let root: MindNode
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.png() }
            .suggestedFileName { "\(Exporter.fileName($0.root.text)).png" }
    }

    @MainActor func png() throws -> Data {
        let renderer = ImageRenderer(content: MindMapView(root: root, scale: 1, twoSided: true)
            .background(.white).environment(\.colorScheme, .light))
        renderer.scale = 2
        let data = NSMutableData()
        guard let image = renderer.cgImage,
              let target = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(target, image, nil)
        guard CGImageDestinationFinalize(target) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }
}

/// Le cadre épouse son texte, jusqu'à une largeur maximale, quelle que soit la place proposée par les piles.
private struct NodeLayout: Layout {
    let limit: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let ideal = text.sizeThatFits(.unspecified)
        return ideal.width <= limit ? ideal : text.sizeThatFits(ProposedViewSize(width: limit, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

private struct NodeWidth: ViewModifier {
    let limit: Double
    func body(content: Content) -> some View { NodeLayout(limit: limit) { content } }
}

private struct NodeBounds: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Sujet au centre, rubriques réparties à droite et à gauche (à droite seulement sur un écran étroit).
struct MindMapView: View {
    let root: MindNode
    let scale: Double
    let twoSided: Bool
    static let colors: [Color] = [.blue, .orange, .green, .purple, .pink, .teal]

    private var split: Int { twoSided ? (root.children.count + 1) / 2 : root.children.count }

    var body: some View {
        HStack(spacing: 48 * scale) {
            if split < root.children.count { side(Array(split..<root.children.count), leading: true) }
            label(root, depth: 0, color: .accentColor)
            side(Array(0..<split), leading: false)
        }
        .padding(32 * scale)
        .backgroundPreferenceValue(NodeBounds.self) { bounds in
            GeometryReader { proxy in
                Canvas { context, _ in
                    for (index, branch) in root.children.enumerated() {
                        draw(from: root, to: branch, color: Self.colors[index % Self.colors.count], bounds, proxy, context)
                    }
                }
            }
        }
        .fixedSize()
    }

    private func side(_ indices: [Int], leading: Bool) -> some View {
        VStack(alignment: leading ? .trailing : .leading, spacing: 24 * scale) {
            ForEach(indices, id: \.self) { index in
                tree(root.children[index], depth: 1, color: Self.colors[index % Self.colors.count], leading: leading)
            }
        }
    }

    private func tree(_ node: MindNode, depth: Int, color: Color, leading: Bool) -> AnyView {
        let children = VStack(alignment: leading ? .trailing : .leading, spacing: 8 * scale) {
            ForEach(node.children) { tree($0, depth: depth + 1, color: color, leading: leading) }
        }
        return AnyView(HStack(spacing: 32 * scale) {
            if leading && !node.children.isEmpty { children }
            label(node, depth: depth, color: color)
            if !leading && !node.children.isEmpty { children }
        })
    }

    private func label(_ node: MindNode, depth: Int, color: Color) -> some View {
        Text(node.text)
            .font(.system(size: (depth == 0 ? 18 : depth == 1 ? 15 : 13) * scale, weight: depth < 2 ? .semibold : .regular))
            .foregroundStyle(depth == 0 ? .white : .primary)
            .multilineTextAlignment(depth == 0 ? .center : .leading)
            .padding(.horizontal, 12 * scale).padding(.vertical, 7 * scale)
            .modifier(NodeWidth(limit: (depth == 0 ? 200 : 240) * scale))
            .background(depth == 0 ? color : color.opacity(depth == 1 ? 0.24 : 0.1), in: .rect(cornerRadius: 10 * scale))
            .anchorPreference(key: NodeBounds.self, value: .bounds) { [node.id: $0] }
    }

    private func draw(from parent: MindNode, to child: MindNode, color: Color, _ bounds: [String: Anchor<CGRect>],
                      _ proxy: GeometryProxy, _ context: GraphicsContext) {
        guard let a = bounds[parent.id].map({ proxy[$0] }), let b = bounds[child.id].map({ proxy[$0] }) else { return }
        let toRight = b.midX > a.midX
        let start = CGPoint(x: toRight ? a.maxX : a.minX, y: a.midY)
        let end = CGPoint(x: toRight ? b.minX : b.maxX, y: b.midY)
        let middle = (start.x + end.x) / 2
        var path = Path()
        path.move(to: start)
        path.addCurve(to: end, control1: CGPoint(x: middle, y: start.y), control2: CGPoint(x: middle, y: end.y))
        context.stroke(path, with: .color(color.opacity(0.7)), lineWidth: 2 * scale)
        for grandchild in child.children { draw(from: child, to: grandchild, color: color, bounds, proxy, context) }
    }
}
