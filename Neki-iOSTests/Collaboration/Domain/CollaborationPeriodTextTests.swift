//
//  CollaborationPeriodTextTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct CollaborationPeriodTextTests {
    @Test("시작일과 종료일을 알면 카드에는 연도까지, 배너에는 월과 일만 적는다")
    func periodText_withBothDates_joinsStartAndEnd() throws {
        let collaboration = try makeCollaboration(start: "2026-09-04T00:00:00", end: "2026-11-08T23:59:59")

        #expect(collaboration.cardPeriodText == "26.09.04 – 26.11.08")
        #expect(collaboration.bannerPeriodText == "09.04 – 11.08")
    }

    @Test("종료일을 모르면 미정이라고 적는다")
    func periodText_withoutEndDate_showsUndecided() throws {
        let collaboration = try makeCollaboration(start: "2026-08-01T00:00:00")

        #expect(collaboration.cardPeriodText == "26.08.01 – 미정")
        #expect(collaboration.bannerPeriodText == "08.01 – 미정")
    }

    @Test("시작일을 모르면 종료일만 적는다")
    func periodText_withoutStartDate_showsOnlyEnd() throws {
        let collaboration = try makeCollaboration(end: "2026-11-08T23:59:59")

        #expect(collaboration.cardPeriodText == "~ 26.11.08")
        #expect(collaboration.bannerPeriodText == "~ 11.08")
    }

    @Test("시작일과 종료일을 모두 모르면 미정이라고만 적는다")
    func periodText_withoutDates_showsUndecided() throws {
        let collaboration = try makeCollaboration()

        #expect(collaboration.cardPeriodText == "미정")
        #expect(collaboration.bannerPeriodText == "미정")
    }

    @Test("오픈 예정이면 오픈일과 요일만 적는다")
    func periodText_upcoming_showsOpeningDay() throws {
        let collaboration = try makeCollaboration(status: .upcoming, start: "2026-12-05T00:00:00", end: "2027-01-31T23:59:59")

        #expect(collaboration.cardPeriodText == "12.05(토) 오픈")
        #expect(collaboration.bannerPeriodText == "12.05(토) 오픈")
    }

    @Test("오픈 예정인데 시작일을 모르면 기간 규칙대로 적는다")
    func periodText_upcomingWithoutStartDate_fallsBackToPeriod() throws {
        #expect(try makeCollaboration(status: .upcoming, end: "2027-01-31T23:59:59").cardPeriodText == "~ 27.01.31")
    }

    @Test("종료된 콜라보도 기간을 그대로 적는다")
    func periodText_ended_showsPeriod() throws {
        let collaboration = try makeCollaboration(status: .ended, start: "2026-09-04T00:00:00", end: "2026-11-08T23:59:59")

        #expect(collaboration.cardPeriodText == "26.09.04 – 26.11.08")
    }

    @Test("날짜는 한국 시간으로 적는다")
    func periodText_usesKoreanDay() throws {
        // 한국 시각 9월 4일 0시는 협정 세계시로 9월 3일 15시입니다.
        let collaboration = try makeCollaboration(start: "2026-09-04T00:00:00", end: "2026-11-08T23:59:59")

        #expect(collaboration.startDate == ISO8601DateFormatter().date(from: "2026-09-03T15:00:00Z"))
        #expect(collaboration.cardPeriodText.hasPrefix("26.09.04"))
    }
}

private extension CollaborationPeriodTextTests {
    func makeCollaboration(
        status: CollaborationStatus = .ongoing,
        start: String? = nil,
        end: String? = nil
    ) throws -> Collaboration {
        Collaboration(
            id: 1,
            name: "겨울 눈사람 한정 프레임",
            imageURL: nil,
            brand: CollaborationBrand(id: 1, name: "포토이즘", imageURL: nil),
            status: status,
            startDate: try start.map(makeDate),
            endDate: try end.map(makeDate),
            isNew: false
        )
    }

    /// 시간대 표시가 없는 한국 시각 문자열을 `Date`로 바꿉니다.
    func makeDate(_ koreanTime: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: koreanTime + "+09:00"))
    }
}
