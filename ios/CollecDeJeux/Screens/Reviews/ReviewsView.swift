import SwiftUI

/// Notes et classement des jeux préférés. Les tier lists viendront ensuite.
struct ReviewsView: View {
    let api: APIClient

    var body: some View {
        Screen("Mes avis") {
            ScrollView {
                EmptyState(
                    icon: "star",
                    title: "Bientôt tes avis",
                    message: "Tu pourras noter tes jeux et classer tes préférés ici."
                )
            }
        }
        .gameDestinations(api: api)
    }
}
