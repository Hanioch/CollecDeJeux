import SwiftUI

@main
struct CollecDeJeuxApp: App {
    @State private var session = Session.live()

    var body: some Scene {
        WindowGroup {
            root
                .environment(session)
                .tint(.collection)
                .preferredColorScheme(.dark)
                .task { await session.start() }
        }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-gallery") {
            GalleryView()
        } else {
            MainTabs()
        }
        #else
        MainTabs()
        #endif
    }
}
