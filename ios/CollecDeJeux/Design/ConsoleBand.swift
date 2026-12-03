import SwiftUI

/// Bandeau de console, comme en haut d'une vraie boîte.
struct ConsoleBand: View {
    let platform: Platform
    let height: CGFloat

    var body: some View {
        let style = CaseStyle.of(platform)
        Text(style.label(for: platform))
            .font(.custom("Manrope-Bold", fixedSize: height * 0.62))
            .foregroundStyle(Color(hex: style.bandText))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, height * 0.45)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
            .background(Color(hex: style.band))
    }
}

/// Jaquette de la collection, avec le bandeau de sa console.
struct BoxCover: View {
    let game: Game
    let platform: Platform

    static let bandHeight: CGFloat = 17

    var body: some View {
        VStack(spacing: 0) {
            ConsoleBand(platform: platform, height: Self.bandHeight)
            Cover(imageID: game.coverImageId, title: game.name, radius: 0)
        }
        .clipShape(.rect(cornerRadius: Radius.cover))
    }
}
