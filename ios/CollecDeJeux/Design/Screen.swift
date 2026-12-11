import SwiftUI

/// Écran avec un en-tête fixe et opaque : le contenu ne passe jamais sous l'heure.
struct Screen<Accessory: View, Content: View>: View {
    private let title: String
    private let isPushed: Bool
    private let accessory: Accessory
    /// Bouton de l'en-tête, avant la roue des réglages (les envies de la Collection).
    private let action: AnyView?
    private let content: Content
    @Environment(\.dismiss) private var dismiss

    /// `accessory` reste sous le titre pendant le défilement (recherche, filtres).
    init(
        _ title: String,
        isPushed: Bool = false,
        action: AnyView? = nil,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.isPushed = isPushed
        self.action = action
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                if isPushed {
                    HStack(spacing: 4) {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color.collection)
                                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Retour")
                        Text(title).textStyle(.title).lineLimit(2).accessibilityAddTraits(.isHeader)
                    }
                    .padding(.leading, -14)
                } else {
                    HStack {
                        Text(title).textStyle(.screenTitle).accessibilityAddTraits(.isHeader)
                        Spacer()
                        if let action { action }
                        NavigationLink(value: AppRoute.settings) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(Color.textSecondary)
                                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Réglages")
                        .padding(.trailing, -12)
                    }
                }
                accessory
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.gutter)
            .padding(.top, isPushed ? 0 : 12)
            .padding(.bottom, 12)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .flatScroll()
        }
        .background(Color.background)
        .background { if isPushed { SwipeBack() } }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

/// Garde le geste de retour depuis le bord, qu'iOS coupe quand sa barre est masquée.
private struct SwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.delegate = self
            navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}
