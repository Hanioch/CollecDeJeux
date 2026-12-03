import SwiftData
import SwiftUI

@main
struct CollecDeJeuxApp: App {
    @State private var session = Session.live()

    var body: some Scene {
        WindowGroup {
            root
                // Visible aussi autour du clavier.
                .background(Color.background.ignoresSafeArea())
                .environment(session)
                .tint(.collection)
                .preferredColorScheme(.dark)
                .modelContainer(for: TranslatedSummary.self)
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
        case .signedOut: SignInView()
        case .welcome: WelcomeView(api: session.api)
        case .signedIn: MainTabs(api: session.api)
        }
    }
}
