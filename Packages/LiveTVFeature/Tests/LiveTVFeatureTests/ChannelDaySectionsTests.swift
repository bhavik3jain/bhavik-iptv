import Foundation
import Testing
@testable import LiveTVFeature

/// The TV's channel page: today opens on what's on, not on last night.
struct ChannelDaySectionsTests {
    private let now = Fixture.now
    private var day: [Double] { [-3, -2, -1, -0.5, 1, 2] }

    @Test func todayStartsAtWhatIsOnWithTheAiredOnesAfterLatestFirst() {
        let programmes = day.map { Fixture.programme("\($0)", start: now.adding(hours: $0), end: now.adding(hours: $0 == -0.5 ? 1 : $0 + 0.5)) }
        let sections = ChannelDaySections.make(programmes.shuffled(), isToday: true, now: now)
        #expect(sections.map(\.kind) == [.onNow, .earlier])
        #expect(sections[0].programmes.map(\.title) == ["-0.5", "1.0", "2.0"])
        #expect(sections[1].programmes.map(\.title) == ["-1.0", "-2.0", "-3.0"])
    }

    @Test func anotherDayKeepsItsOrderAndNoSectionIsEmpty() {
        let programmes = [-26.0, -25].map { Fixture.programme("\($0)", start: now.adding(hours: $0), end: now.adding(hours: $0 + 1)) }
        #expect(ChannelDaySections.make(programmes, isToday: false, now: now).map(\.kind) == [.wholeDay])
        #expect(ChannelDaySections.make(programmes, isToday: true, now: now).map(\.kind) == [.earlier])
        #expect(ChannelDaySections.make([], isToday: true, now: now).isEmpty)
    }
}
