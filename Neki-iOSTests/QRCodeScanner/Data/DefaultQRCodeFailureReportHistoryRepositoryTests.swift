//
//  DefaultQRCodeFailureReportHistoryRepositoryTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import ComposableArchitecture
import Foundation
import Testing
@testable import Neki_iOS

struct DefaultQRCodeFailureReportHistoryRepositoryTests {
    @Test("앱을 다시 실행해도 같은 날에는 보낸 것으로 보고 다음 날에는 다시 보낸다")
    func hasSentToday_resetsNextDay() async throws {
        let suiteName = "QRCodeFailureReportHistoryTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let now = LockIsolated(Date(timeIntervalSince1970: 1_800_000_000))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let fixedCalendar = calendar
        func makeRepository() throws -> DefaultQRCodeFailureReportHistoryRepository {
            DefaultQRCodeFailureReportHistoryRepository(
                defaults: try #require(UserDefaults(suiteName: suiteName)),
                calendar: fixedCalendar,
                now: { now.value }
            )
        }
        let imageReport = try makeReport(stage: .image)
        let pageReport = try makeReport(stage: .page)

        try await makeRepository().markSent(.notification, for: imageReport)

        #expect(try await makeRepository().hasSentToday(.notification, for: imageReport))
        #expect(try await makeRepository().hasSentToday(.notification, for: pageReport) == false)
        #expect(try await makeRepository().hasSentToday(.htmlDump, for: imageReport) == false)

        now.withValue { $0 += 24 * 60 * 60 }
        #expect(try await makeRepository().hasSentToday(.notification, for: imageReport) == false)
    }
}

private extension DefaultQRCodeFailureReportHistoryRepositoryTests {
    func makeReport(stage: QRParsingFailure.FailedRequest.Stage) throws -> QRCodeFailureReport {
        QRCodeFailureReport(
            sourceURL: try #require(URL(string: "https://example.com/id")),
            brand: .life4cut,
            reason: .httpStatus(403),
            request: .init(stage: stage, host: "example.com"),
            userID: 7
        )
    }
}
