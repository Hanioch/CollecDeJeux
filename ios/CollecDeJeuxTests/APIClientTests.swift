import Foundation
import Synchronization
import Testing
@testable import CollecDeJeux

nonisolated final class MemoryStore: TokenStore {
    private let value: Mutex<Tokens?>
    init(_ tokens: Tokens?) { value = Mutex(tokens) }
    func load() -> Tokens? { value.withLock { $0 } }
    func save(_ tokens: Tokens?) { value.withLock { $0 = tokens } }
}

/// Répond aux requêtes sans réseau.
nonisolated final class StubProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (Int, String)
    static let handler = Mutex<Handler?>(nil)
    static let requests = Mutex<[URLRequest]>([])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        Self.requests.withLock { $0.append(request) }
        do {
            let (status, body) = try Self.handler.withLock { $0 }!(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}

@Suite(.serialized)
struct APIClientTests {
    let store = MemoryStore(Tokens(access: "old", refresh: "r1"))

    func client(_ handler: @escaping StubProtocol.Handler) -> APIClient {
        StubProtocol.handler.withLock { $0 = handler }
        StubProtocol.requests.withLock { $0 = [] }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return APIClient(
            baseURL: URL(string: "http://test.invalid/api/v1/")!,
            session: URLSession(configuration: configuration),
            store: store
        )
    }

    func paths() -> [String] { StubProtocol.requests.withLock { $0.map { $0.url!.path() } } }

    nonisolated static let renewing: StubProtocol.Handler = { request in
        if request.url!.path().hasSuffix("refresh") { return (200, #"{"access":"new","refresh":"r2"}"#) }
        return request.value(forHTTPHeaderField: "Authorization") == "Bearer new" ? (200, "[]") : (401, "{}")
    }

    @Test func expiredTokenIsRenewedOnceForParallelRequests() async throws {
        let api = client(Self.renewing)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<5 { group.addTask { let _: [Int] = try await api.get("collection") } }
            try await group.waitForAll()
        }
        #expect(paths().filter { $0.hasSuffix("refresh") }.count == 1)
        #expect(store.load() == Tokens(access: "new", refresh: "r2"))
    }

    @Test func refusedRefreshSignsOut() async {
        let api = client { _ in (401, "{}") }
        await #expect(throws: APIError.signedOut) { try await api.send("GET", "me") }
        #expect(store.load() == nil)
        #expect(await !api.isSignedIn)
    }

    @Test func networkFailureKeepsSession() async {
        let api = client { request in
            if request.url!.path().hasSuffix("refresh") { throw URLError(.notConnectedToInternet) }
            return (401, "{}")
        }
        await #expect(throws: APIError.offline) { try await api.send("GET", "me") }
        #expect(store.load() != nil)
    }

    @Test func gameListIsDecoded() async throws {
        let api = client { _ in
            (200, #"""
            {"results":[{"id":1,"name":"Jeu","cover_image_id":"co1","first_release_date":"2015-05-19",
            "platforms":[{"id":6,"name":"PC","abbreviation":"","logo_image_id":""}]}],"next_page":2}
            """#)
        }
        let page: Page<Game> = try await api.get("search/games", query: ["q": "a+b é"])
        #expect(page.nextPage == 2)
        #expect(page.results[0].firstReleaseDate?.year == 2015)
        #expect(page.results[0].platforms[0].shortName == "PC")
        let url = StubProtocol.requests.withLock { $0[0].url!.absoluteString }
        #expect(url == "http://test.invalid/api/v1/search/games?q=a%2Bb%20%C3%A9")
    }

    @Test func serverMessagesAreShown() {
        let body = Data(#"{"email":["Un compte existe déjà."]}"#.utf8)
        #expect(APIError(status: 400, body: body) == .rejected("Un compte existe déjà."))
        #expect(APIError(status: 503, body: Data()) == .catalogUnavailable)
        #expect(APIError(status: 500, body: Data("<html>".utf8)) == .server)
    }

    @Test func timestamps() throws {
        let plain = try #require(APIClient.timestamp("2026-12-03T02:00:00+01:00"))
        let precise = try #require(APIClient.timestamp("2026-12-03T01:00:00.123456Z"))
        #expect(abs(precise.timeIntervalSince(plain) - 0.123456) < 0.0001)
        #expect(APIClient.timestamp("hier") == nil)
    }
}
