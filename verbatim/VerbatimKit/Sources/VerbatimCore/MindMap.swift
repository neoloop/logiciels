import Foundation

public struct MindNode: Identifiable, Hashable, Sendable {
    public var id: String
    public var text: String
    public var children: [MindNode]
    public init(id: String, text: String, children: [MindNode] = []) { self.id = id; self.text = text; self.children = children }
}

public enum MindMap {
    /// Sujet au centre, une branche par rubrique, puis les actions regroupées par responsable.
    public static func build(_ recording: Recording) -> MindNode? {
        guard let summary = recording.summary else { return nil }
        var branches = summary.sections.enumerated().filter { !$0.element.bullets.isEmpty }.map { index, section in
            MindNode(id: "s\(index)", text: section.heading, children: section.bullets.enumerated().map {
                MindNode(id: "s\(index).\($0.offset)", text: $0.element)
            })
        }
        if !summary.actions.isEmpty {
            var owners: [String] = []
            for item in summary.actions where !owners.contains(item.owner) { owners.append(item.owner) }
            let children = owners.enumerated().flatMap { index, owner -> [MindNode] in
                let tasks = summary.actions.enumerated().filter { $0.element.owner == owner }.map { position, item in
                    MindNode(id: "a\(position)", text: item.due.isEmpty ? item.task : "\(item.task) (\(item.due))")
                }
                return owner.isEmpty ? tasks : [MindNode(id: "o\(index)", text: owner, children: tasks)]
            }
            branches.append(MindNode(id: "actions", text: "Actions", children: children))
        }
        guard !branches.isEmpty else { return nil }
        return MindNode(id: "root", text: recording.title, children: branches)
    }

    /// Carte au format Mermaid, affichée directement par Obsidian.
    public static func mermaid(_ root: MindNode) -> String {
        var lines = ["mindmap"]
        var counter = 0
        func visit(_ node: MindNode, depth: Int) {
            let text = node.text.replacingOccurrences(of: "\"", with: "'")
                .replacingOccurrences(of: "`", with: "'")
                .split(whereSeparator: \.isNewline).joined(separator: " ")
            lines.append(String(repeating: "  ", count: depth) + (depth == 1 ? "root((\"\(text)\"))" : "n\(counter)[\"\(text)\"]"))
            counter += 1
            node.children.forEach { visit($0, depth: depth + 1) }
        }
        visit(root, depth: 1)
        return lines.joined(separator: "\n")
    }
}
