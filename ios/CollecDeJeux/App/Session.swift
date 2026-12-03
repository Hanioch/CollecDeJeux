import Foundation
import Observation

/// État de connexion partagé par toute l'app.
@Observable
final class Session {
    private(set) var isSignedIn = false
    let api: APIClient

    init(api: APIClient) {
        self.api = api
    }

    func start() async {
        await api.whenSignedOut { [weak self] in
            Task { @MainActor in self?.isSignedIn = false }
        }
        isSignedIn = await api.isSignedIn
    }

    static func live() -> Session {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String,
              let url = URL(string: text) else { fatalError("APIBaseURL manque dans Info.plist") }
        return Session(api: APIClient(baseURL: url))
    }
}
