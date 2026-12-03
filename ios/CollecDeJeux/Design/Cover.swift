import SwiftUI

/// Jaquette IGDB. Sans image, le titre prend sa place.
struct Cover: View {
    let imageID: String
    let title: String
    var radius = Radius.cover

    var body: some View {
        Color.surfaceRaised
            .aspectRatio(264.0 / 374.0, contentMode: .fit)
            .overlay {
                AsyncImage(url: Self.url(imageID)) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Text(title)
                            .textStyle(.caption, color: .textSecondary)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                            .padding(6)
                    }
                }
            }
            .clipShape(.rect(cornerRadius: radius))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
    }

    static func url(_ imageID: String, size: String = "cover_big_2x") -> URL? {
        guard !imageID.isEmpty else { return nil }
        return URL(string: "https://images.igdb.com/igdb/image/upload/t_\(size)/\(imageID).jpg")
    }
}

/// Rangée de trois jaquettes posées sur une tablette, avec une étiquette sous chacune.
struct ShelfRow<Item: Identifiable, Content: View, Label: View>: View {
    let items: [Item]
    @ViewBuilder let content: (Item) -> Content
    @ViewBuilder let label: (Item) -> Label

    var body: some View {
        VStack(spacing: 0) {
            columns(content)
            Rectangle()
                .fill(Color.separatorLine)
                .frame(height: 4)
                .accessibilityHidden(true)
            columns(label).padding(.top, 6)
        }
    }

    private func columns(_ cell: @escaping (Item) -> some View) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            ForEach(items) { cell($0).frame(maxWidth: .infinity) }
            // Les rangées incomplètes gardent la largeur de trois colonnes.
            ForEach(items.count..<max(3, items.count), id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            }
        }
        .padding(.horizontal, Spacing.gutter)
    }
}
