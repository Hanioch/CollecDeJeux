import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case search, news, collection, planning

    var id: Self { self }

    var title: String {
        switch self {
        case .search: "Recherche"
        case .news: "Nouveautés"
        case .collection: "Collection"
        case .planning: "Planning"
        }
    }

    var icon: String {
        switch self {
        case .search: "magnifyingglass"
        case .news: "gamecontroller"
        case .collection: "shippingbox"
        case .planning: "calendar"
        }
    }
}

/// Quatre onglets, chacun avec son historique. La barre système est remplacée :
/// son effet de verre (iOS 26 et plus) sort de la direction visuelle.
struct MainTabs: View {
    @State private var selection: AppTab = .search

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selection) {
                ForEach(AppTab.allCases) { tab in
                    Tab(value: tab) {
                        NavigationStack { TabRoot(tab: tab) }
                            .toolbarVisibility(.hidden, for: .tabBar)
                    }
                }
            }
            TabBar(selection: $selection)
        }
        .background(Color.tabBar)
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

struct TabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button { selection = tab } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 20, weight: .medium))
                            .frame(height: 24)
                        // Taille fixe, comme la barre système : l'appui long l'affiche en grand.
                        Text(tab.title).font(.custom("Manrope-SemiBold", fixedSize: 11))
                    }
                    .foregroundStyle(selection == tab ? Color.collection : .textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Label(tab.title, systemImage: tab.icon) }
            }
        }
        .background(alignment: .top) {
            Rectangle().fill(Color.separatorLine).frame(height: 1)
        }
        .background(Color.tabBar, ignoresSafeAreaEdges: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

/// Contenu provisoire : chaque onglet reçoit son écran à l'étape 5.
private struct TabRoot: View {
    let tab: AppTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(tab.title)
                    .textStyle(.screenTitle)
                    .accessibilityAddTraits(.isHeader)
                EmptyState(icon: tab.icon, title: emptyTitle, message: emptyMessage)
            }
            .padding(Spacing.gutter)
        }
        .flatScroll()
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private var emptyTitle: String {
        switch tab {
        case .search: "Trouve un jeu"
        case .news: "Aucune sortie à afficher"
        case .collection: "Ta collection est vide"
        case .planning: "Rien de prévu"
        }
    }

    private var emptyMessage: String {
        switch tab {
        case .search: "Cherche par titre, par genre ou par studio."
        case .news: "Choisis tes genres favoris pour voir leurs sorties."
        case .collection: "Ajoute un jeu depuis la recherche."
        case .planning: "Suis un studio ou une console pour voir ses sorties à venir."
        }
    }
}
