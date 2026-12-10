import Foundation
import Testing
@testable import CollecDeJeux

struct CommunityTests {
    @Test func handlesFollowTheServerRules() {
        #expect(Handle.normalize(" @Luna_92 ") == "luna_92")
        #expect(Handle.problem("luna_92") == nil && Handle.problem("jean.dupont") == nil)
        for bad in ["ab", String(repeating: "a", count: 21), "jean..dupont", ".luna", "luna.", "lüna", "a b"] {
            #expect(Handle.problem(bad) != nil, "\(bad)")
        }
    }

    @Test func profileLinksAreRecognized() {
        #expect(UserRoute(url: URL(string: "https://collessio.boubker.be/u/Luna")!)?.handle == "luna")
        #expect(UserRoute(url: URL(string: "collessio://u/luna")!)?.handle == "luna")
        #expect(UserRoute(url: URL(string: "https://collessio.boubker.be/regles")!) == nil)
        #expect(UserRoute(url: URL(string: "https://collessio.boubker.be/u/")!) == nil)
    }

    @Test func publicProfileDecodesWithoutHiddenSections() throws {
        let json = #"{"handle": "luna", "member_since": "2026-12-01T10:00:00Z", "tier_lists": []}"#
        let profile: PublicProfile = try APIClient.decode(Data(json.utf8))
        #expect(profile.handle == "luna" && profile.reviews == nil && profile.tierLists?.isEmpty == true)
    }
}
