import SwiftUI

extension Color {
    static let background = Color(hex: 0x0B0D10)
    static let surface = Color(hex: 0x13161B)
    static let surfaceRaised = Color(hex: 0x161A20)
    static let tabBar = Color(hex: 0x111419)
    static let separatorLine = Color(hex: 0x20252D)
    static let textPrimary = Color(hex: 0xEEF1F5)
    static let textSecondary = Color(hex: 0xA7AFBB)
    /// Collection, onglet actif, liens.
    static let collection = Color(hex: 0x8CB4FF)
    static let wish = Color(hex: 0xFF6B6B)
    /// Notes et avis.
    static let review = Color(hex: 0xF5C451)
    /// Texte sur un bouton plein.
    static let onAccent = Color(hex: 0x0B0D10)

    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum Radius {
    static let card: CGFloat = 12
    static let cover: CGFloat = 8
}

enum Spacing {
    static let gutter: CGFloat = 16
    static let touchTarget: CGFloat = 44
}

/// Styles de texte. Tous suivent la taille choisie dans les réglages iOS.
enum TextStyle {
    case screenTitle, title, headline, body, button, caption

    var font: Font {
        switch self {
        case .screenTitle: .custom("Manrope-ExtraBold", size: 30, relativeTo: .largeTitle)
        case .title: .custom("Manrope-Bold", size: 21, relativeTo: .title2)
        case .headline: .custom("Manrope-SemiBold", size: 16, relativeTo: .headline)
        // Medium : en clair sur fond sombre, Regular paraît trop maigre.
        case .body: .custom("Manrope-Medium", size: 16, relativeTo: .body)
        case .button: .custom("Manrope-Bold", size: 16, relativeTo: .headline)
        case .caption: .custom("Manrope-Medium", size: 13, relativeTo: .footnote)
        }
    }
}

extension View {
    func textStyle(_ style: TextStyle, color: Color = .textPrimary) -> some View {
        font(style.font).foregroundStyle(color)
    }
}

extension View {
    /// Pour les écrans sans en-tête fixe : le contenu ne passe pas sous l'heure.
    func coversStatusBar() -> some View {
        overlay(alignment: .top) {
            Color.background.frame(height: 0).background(Color.background, ignoresSafeAreaEdges: .top)
        }
    }

    /// Fond de l'app, sans le flou qu'iOS 26 ajoute en haut et en bas des listes.
    @ViewBuilder func flatScroll() -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectHidden(true, for: .all).background(Color.background)
        } else {
            background(Color.background)
        }
    }
}
