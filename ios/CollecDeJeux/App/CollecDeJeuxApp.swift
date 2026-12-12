import SwiftData
import SwiftUI

@main
struct CollecDeJeuxApp: App {
    private let container: ModelContainer
    @State private var session: Session

    init() {
        // Jaquettes déjà vues, lisibles hors ligne. IGDB les déclare valables un an.
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 500 << 20)
        container = Self.openContainer()
        _session = State(initialValue: Session.live(container: container))
    }

    /// Base illisible : mieux vaut repartir sans cache que ne plus s'ouvrir.
    private static func openContainer() -> ModelContainer {
        let schema = Schema([TranslatedSummary.self, StoredDocument.self])
        return (try? ModelContainer(for: schema))
            ?? (try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
    }

    var body: some Scene {
        WindowGroup {
            root
                // Visible aussi autour du clavier.
                .background(Color.background.ignoresSafeArea())
                .environment(session)
                .tint(.collection)
                .preferredColorScheme(.dark)
                .modelContainer(container)
                .environment(session.store)
                .task { await session.start() }
        }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-gallery") {
            GalleryView()
        } else {
            content
        }
        #else
        content
        #endif
    }

    @ViewBuilder private var content: some View {
        switch session.state {
        case .loading: Color.background.ignoresSafeArea()
        // Visiteur : l'app s'ouvre quand même, les fonctions du compte demandent de se connecter.
        case .signedOut: MainTabs(api: session.api, store: session.store)
        case .welcome: WelcomeView(api: session.api, store: session.store)
        case .signedIn: MainTabs(api: session.api, store: session.store)
        }
    }
}
