//
//  CollaborationBadgeTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct CollaborationBadgeTests {
    private let today = KSTDay(year: 2026, month: 12, day: 28)

    @Test("종료일 3일 전부터 당일까지 종료 배지를 붙이고, 당일에는 오늘 종료라고 적는다")
    func badge_endDateWithinThreeDays_isEndingSoon() throws {
        #expect(try makeCollaboration(end: "2026-12-31T23:59:59").badge(on: today) == .endingSoon(daysLeft: 3))
        #expect(try makeCollaboration(end: "2026-12-29T23:59:59").badge(on: today) == .endingSoon(daysLeft: 1))
        #expect(try makeCollaboration(end: "2026-12-28T23:59:59").badge(on: today) == .endingSoon(daysLeft: 0))

        #expect(CollaborationBadge.endingSoon(daysLeft: 3).text == "3일 뒤 종료")
        #expect(CollaborationBadge.endingSoon(daysLeft: 1).text == "1일 뒤 종료")
        #expect(CollaborationBadge.endingSoon(daysLeft: 0).text == "오늘 종료")
    }

    @Test("종료일이 4일 넘게 남았거나 이미 지났으면 종료 배지를 붙이지 않는다")
    func badge_endDateOutOfRange_isNil() throws {
        #expect(try makeCollaboration(end: "2027-01-01T23:59:59").badge(on: today) == nil)
        #expect(try makeCollaboration(end: "2026-12-27T23:59:59").badge(on: today) == nil)
    }

    @Test("종료일을 모르면 종료 배지를 붙이지 않는다")
    func badge_withoutEndDate_hasNoEndingBadge() throws {
        #expect(try makeCollaboration(start: "2026-08-01T00:00:00").badge(on: today) == nil)
        #expect(try makeCollaboration(start: "2026-08-01T00:00:00", isNew: true).badge(on: today) == .new)
    }

    @Test("오픈일 3일 전부터 당일까지 오픈 배지를 붙이고, 당일에는 오늘 오픈이라고 적는다")
    func badge_startDateWithinThreeDays_isOpeningSoon() throws {
        #expect(try makeCollaboration(status: .upcoming, start: "2026-12-31T00:00:00").badge(on: today) == .openingSoon(daysLeft: 3))
        #expect(try makeCollaboration(status: .upcoming, start: "2026-12-29T00:00:00").badge(on: today) == .openingSoon(daysLeft: 1))
        #expect(try makeCollaboration(status: .ongoing, start: "2026-12-28T00:00:00").badge(on: today) == .openingSoon(daysLeft: 0))

        #expect(CollaborationBadge.openingSoon(daysLeft: 3).text == "3일 뒤 오픈")
        #expect(CollaborationBadge.openingSoon(daysLeft: 0).text == "오늘 오픈")
    }

    @Test("오픈일이 4일 넘게 남았거나 이미 지났으면 오픈 배지를 붙이지 않는다")
    func badge_startDateOutOfRange_isNil() throws {
        #expect(try makeCollaboration(status: .upcoming, start: "2027-01-01T00:00:00").badge(on: today) == nil)
        #expect(try makeCollaboration(status: .ongoing, start: "2026-12-27T00:00:00").badge(on: today) == nil)
    }

    @Test("배지는 종료, 오픈, 새 콜라보 순으로 먼저 맞는 하나만 붙인다")
    func badge_priority_isEndingThenOpeningThenNew() throws {
        let endingAndOpening = try makeCollaboration(status: .upcoming, start: "2026-12-29T00:00:00", end: "2026-12-30T23:59:59", isNew: true)
        let openingAndNew = try makeCollaboration(status: .upcoming, start: "2026-12-30T00:00:00", end: "2027-02-28T23:59:59", isNew: true)
        let onlyNew = try makeCollaboration(start: "2026-12-01T00:00:00", end: "2027-02-28T23:59:59", isNew: true)

        #expect(endingAndOpening.badge(on: today) == .endingSoon(daysLeft: 2))
        #expect(openingAndNew.badge(on: today) == .openingSoon(daysLeft: 2))
        #expect(onlyNew.badge(on: today) == .new)
        #expect(CollaborationBadge.new.text == "NEW")
    }

    @Test("종료된 콜라보에는 날짜 배지를 붙이지 않는다")
    func badge_endedCollaboration_hasNoDateBadge() throws {
        #expect(try makeCollaboration(status: .ended, start: "2026-12-28T00:00:00", end: "2026-12-28T23:59:59").badge(on: today) == nil)
    }

    @Test("남은 날은 한국 날짜로 센다")
    func badge_countsDaysInKoreanTime() throws {
        let collaboration = try makeCollaboration(end: "2026-12-31T00:00:00")
        let lateNight = try makeDate("2026-12-28T23:59:59")
        let nextMidnight = try makeDate("2026-12-29T00:00:00")

        #expect(collaboration.badge(on: lateNight.kstDay) == .endingSoon(daysLeft: 3))
        #expect(collaboration.badge(on: nextMidnight.kstDay) == .endingSoon(daysLeft: 2))
    }
}

private extension CollaborationBadgeTests {
    func makeCollaboration(
        status: CollaborationStatus = .ongoing,
        start: String? = nil,
        end: String? = nil,
        isNew: Bool = false
    ) throws -> Collaboration {
        Collaboration(
            id: 1,
            name: "겨울 눈사람 한정 프레임",
            imageURL: nil,
            brand: CollaborationBrand(id: 1, name: "포토이즘", imageURL: nil),
            status: status,
            startDate: try start.map(makeDate),
            endDate: try end.map(makeDate),
            isNew: isNew
        )
    }

    /// 시간대 표시가 없는 한국 시각 문자열을 `Date`로 바꿉니다.
    func makeDate(_ koreanTime: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: koreanTime + "+09:00"))
    }
}
