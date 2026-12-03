import SwiftUI

/// Éléments à la suite, avec retour à la ligne.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var isCentered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX + (isCentered ? (bounds.width - row.width) / 2 : 0)
            for (index, size) in row.items {
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [(Int, CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            // Trop large pour une ligne : le texte passe sur plusieurs.
            if size.width > width { size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            let gap = rows[rows.count - 1].items.isEmpty ? 0 : spacing
            if gap > 0, rows[rows.count - 1].width + gap + size.width > width { rows.append(Row()) }
            let last = rows.count - 1
            rows[last].width += (rows[last].items.isEmpty ? 0 : spacing) + size.width
            rows[last].height = max(rows[last].height, size.height)
            rows[last].items.append((index, size))
        }
        return rows
    }
}

/// Option qui se coche et se décoche.
struct ChipToggle: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            Text(label)
                .textStyle(.headline, color: isOn ? .onAccent : .textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: Spacing.touchTarget)
                .background(isOn ? Color.collection : .surfaceRaised, in: .rect(cornerRadius: Radius.card))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Choix exclusif parmi un nombre variable d'options : plateforme, édition.
struct ChipChoice<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value

    var body: some View {
        FlowLayout {
            ForEach(options, id: \.value) { option in
                ChipToggle(label: option.label, isOn: Binding { option.value == selection } set: { _ in selection = option.value })
            }
        }
    }
}
