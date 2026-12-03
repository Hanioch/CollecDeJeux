import Foundation
import Testing
import UIKit
@testable import CollecDeJeux

struct DayTests {
    @Test func readsAndWrites() throws {
        let day = try JSONDecoder().decode([Day].self, from: Data(#"["2015-05-09"]"#.utf8))
        #expect(day == [Day(year: 2015, month: 5, day: 9)])
        #expect(String(decoding: try JSONEncoder().encode(day), as: UTF8.self) == #"["2015-05-09"]"#)
        #expect(Day("2015-13-01") == nil)
        #expect(Day("bientôt") == nil)
    }

    @Test func labels() {
        let day = Day(year: 2027, month: 8, day: 1)
        #expect(day.label() == "1er août 2027")
        #expect(day.label(.month) == "août 2027")
        #expect(day.label(.q3) == "3e trimestre 2027")
        #expect(day.label(.year) == "2027")
    }

    @Test func order() {
        #expect(Day(year: 2026, month: 12, day: 31) < Day(year: 2027, month: 1, day: 1))
    }
}

struct FontTests {
    @Test(arguments: ["Regular", "Medium", "SemiBold", "Bold", "ExtraBold"])
    func manropeIsEmbedded(weight: String) {
        #expect(UIFont(name: "Manrope-\(weight)", size: 16) != nil)
    }
}
