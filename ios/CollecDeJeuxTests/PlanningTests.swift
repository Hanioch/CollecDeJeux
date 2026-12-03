import Foundation
import Testing
@testable import CollecDeJeux

struct PlanningTests {
    private let studio = PlanningEntry.Reason(type: .company, id: 1, name: "FromSoftware")
    private let ps5 = PlanningEntry.Reason(type: .platform, id: 167, name: "PS5")
    private let pc = PlanningEntry.Reason(type: .platform, id: 6, name: "PC")

    private func entry(_ id: Int, _ date: String?, _ reasons: [PlanningEntry.Reason]) -> PlanningEntry {
        let game = Game(id: id, name: "Jeu \(id)", coverImageId: "", firstReleaseDate: nil, platforms: [])
        return PlanningEntry(game: game, date: date.flatMap { Day($0) }, precision: date == nil ? .tbd : .day, platforms: [], reasons: reasons)
    }

    private var planning: Planning {
        Planning(
            dated: [entry(1, "2026-12-31", [studio]), entry(2, "2027-01-14", [ps5]), entry(3, "2027-01-14", [studio, ps5]), entry(4, "2027-01-20", [pc])],
            toConfirm: [entry(5, nil, [pc, ps5])]
        )
    }

    @Test func groupsByMonthThenDay() {
        let days = planning.days
        #expect(days.map(\.month) == ["décembre 2026", "janvier 2027", nil])
        #expect(days.map { $0.entries.count } == [1, 2, 1])
        #expect(days[1].day.weekdayLabel == "Jeudi 14")
        #expect(Day(year: 2027, month: 1, day: 1).weekdayLabel == "Vendredi 1er")
    }

    @Test func filtersByReason() {
        #expect(planning.reasons == [studio, pc, ps5])
        let filtered = planning.filtered(by: ps5)
        #expect(filtered.dated.map(\.game.id) == [2, 3] && filtered.toConfirm.count == 1)
        #expect(planning.filtered(by: nil).dated.count == 4)
    }

    @Test func explainsWhy() {
        #expect(planning.dated[2].reasonLabels == ["Studio suivi : FromSoftware", "Console suivie : PS5"])
        #expect(planning.toConfirm[0].reasonLabels == ["Consoles suivies : PC, PS5"])
        #expect(planning.toConfirm[0].dateLabel == "Sans date")
    }
}

extension APIClientTests {
    @Test func planningIsDecodedAndFollowBumpsRevision() async throws {
        let api = client { request in
            if request.url!.path().hasSuffix("planning") {
                return (200, #"{"dated":[{"game":{"id":1,"name":"Jeu","cover_image_id":"","first_release_date":null,"platforms":[]},"date":"2027-01-14","precision":"day","platforms":[],"reasons":[{"type":"platform","id":130,"name":"Switch"}]}],"to_confirm":[]}"#)
            }
            return (200, #"{"companies":[],"platforms":[]}"#)
        }
        let planning: Planning = try await api.get("planning")
        #expect(planning.days.count == 1)
        let follows = Follows(api: api)
        await follows.load()
        await follows.toggle(Self.switchPlatform)
        #expect(follows.isFollowing(Self.switchPlatform) && follows.revision == 1)
    }
}
