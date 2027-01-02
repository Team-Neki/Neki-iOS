//
//  QRCodeScannerClientTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 10/28/26.
//

import ComposableArchitecture
import Foundation
import Testing
@testable import Neki_iOS

struct QRCodeScannerClientTests {
    @Test("미지원 브랜드는 실패를 즉시 반환하고 dump를 background에서 시작한다")
    func parseUnsupportedBrand_returnsBeforeBackgroundDumpCompletes() async throws {
        let reportRepository = RecordingReportRepository()
        let dumpRepository = RecordingDumpRepository()
        let client = makeClient(
            scanRepository: FailingScanRepository(),
            dumpRepository: dumpRepository,
            reportRepository: reportRepository
        )

        do {
            _ = try await client.parse("https://unsupported.example.com/qr")
            Issue.record("미지원 브랜드 오류가 필요합니다.")
        } catch let error as QRParseError {
            guard case .unsupportedBrand = error else {
                Issue.record("예상하지 못한 오류: \(error)")
                return
            }
        }

        #expect(await dumpRepository.waitForUploadCount(1))
        #expect(await reportRepository.waitForReportCount(1))
        #expect(await dumpRepository.uploadCount == 1)
        #expect(await reportRepository.reports.map(\.reason) == [.unsupportedBrand])
    }

    @Test("같은 URL은 순차·동시 호출에서 세션당 한 번만 dump한다")
    func parseUnsupportedBrand_deduplicatesSameURL() async {
        let dumpRepository = RecordingDumpRepository()
        let client = makeClient(scanRepository: FailingScanRepository(), dumpRepository: dumpRepository)
        let url = "https://unsupported.example.com/qr"
        let sentinelURL = "https://unsupported.example.com/sentinel"

        async let first: Void = ignoreError { _ = try await client.parse(url) }
        async let second: Void = ignoreError { _ = try await client.parse(url) }
        _ = await (first, second)
        await ignoreError { _ = try await client.parse(url) }
        await ignoreError { _ = try await client.parse(sentinelURL) }

        #expect(await dumpRepository.waitForUploadCount(2))
        #expect(await dumpRepository.fetchedURLs.map(\.absoluteString) == [url, sentinelURL])
    }

    @Test("서로 다른 URL의 dump도 한 번에 하나만 실행한다")
    func parseUnsupportedBrand_serializesDifferentURLs() async {
        let dumpRepository = RecordingDumpRepository(operationDelay: .milliseconds(50))
        let client = makeClient(scanRepository: FailingScanRepository(), dumpRepository: dumpRepository)

        async let first: Void = ignoreError {
            _ = try await client.parse("https://unsupported.example.com/first")
        }
        async let second: Void = ignoreError {
            _ = try await client.parse("https://unsupported.example.com/second")
        }
        _ = await (first, second)

        #expect(await dumpRepository.waitForUploadCount(2))
        #expect(await dumpRepository.uploadCount == 2)
        #expect(await dumpRepository.maximumConcurrentOperationCount == 1)
    }

    @Test("지원 브랜드 파싱 성공은 dump 의존성을 호출하지 않는다")
    func parseSupportedBrand_doesNotStartDump() async throws {
        let dumpRepository = RecordingDumpRepository()
        let client = makeClient(scanRepository: SupportedScanRepository(), dumpRepository: dumpRepository)

        _ = try await client.parse("https://supported.example.com/qr")
        await Task.yield()

        #expect(await dumpRepository.fetchCount == 0)
        #expect(await dumpRepository.ticketCount == 0)
        #expect(await dumpRepository.uploadCount == 0)
    }

    @Test("실패한 dump URL은 예약을 해제해 재스캔할 수 있다")
    func parseUnsupportedBrand_releasesFailedDumpReservation() async {
        let dumpRepository = RecordingDumpRepository(preparationFailureCount: 1)
        let client = makeClient(scanRepository: FailingScanRepository(), dumpRepository: dumpRepository)
        let url = "https://unsupported.example.com/retry"

        await ignoreError { _ = try await client.parse(url) }
        #expect(await dumpRepository.waitForFetchCount(1))

        for _ in 0..<100 {
            guard await dumpRepository.fetchCount < 2 else { break }
            await ignoreError { _ = try await client.parse(url) }
            try? await Task.sleep(for: .milliseconds(1))
        }

        #expect(await dumpRepository.waitForUploadCount(1))
        #expect(await dumpRepository.fetchCount == 2)
        #expect(await dumpRepository.uploadCount == 1)
    }

    @Test("지원 브랜드의 고장은 주소가 달라도 브랜드와 원인마다 한 번만 알린다")
    func parseSupportedBrandFailure_reportsOncePerBrandAndReason() async {
        let reportRepository = RecordingReportRepository()
        let scanRepository = FailingScanRepository { url in
            let reason: QRParsingFailure.Reason = url.lastPathComponent == "missing" ? .httpStatus(404) : .unexpectedStructure
            return QRParsingFailure(brand: .harufilm, reason: reason, request: nil, guidance: .imageDownloadFailed)
        }
        let client = makeClient(
            scanRepository: scanRepository,
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository
        )

        for path in ["first", "second", "missing"] {
            await ignoreError { _ = try await client.parse("https://haru.example.com/\(path)") }
        }

        #expect(await reportRepository.waitForReportCount(2))
        // 알림은 서로 기다리지 않으므로 순서는 정해져 있지 않습니다.
        #expect(Set(await reportRepository.reports.map(\.reason)) == [.unexpectedStructure, .httpStatus(404)])
        #expect(await reportRepository.reports.map(\.brand) == [.harufilm, .harufilm])
    }

    @Test("알리지 않는 원인은 안내만 반환하고 알림과 dump를 보내지 않는다")
    func parseSilentFailure_sendsNothing() async {
        let reportRepository = RecordingReportRepository()
        let dumpRepository = RecordingDumpRepository()
        let scanRepository = FailingScanRepository { url in
            guard url.lastPathComponent == "silent" else { return FailingScanRepository.unsupportedBrand }
            return QRParsingFailure(brand: .photoism, reason: .webViewRequired, request: nil, guidance: .fallbackToWebView(url))
        }
        let client = makeClient(
            scanRepository: scanRepository,
            dumpRepository: dumpRepository,
            reportRepository: reportRepository
        )

        // 뒤이어 보낸 알림이 도착하면 앞선 실패는 이미 처리가 끝난 것입니다.
        await ignoreError { _ = try await client.parse("https://example.com/silent") }
        await ignoreError { _ = try await client.parse("https://example.com/sentinel") }

        #expect(await reportRepository.waitForReportCount(1))
        #expect(await dumpRepository.waitForUploadCount(1))
        #expect(await reportRepository.reports.map(\.reason) == [.unsupportedBrand])
        #expect(await dumpRepository.fetchedURLs.map(\.lastPathComponent) == ["sentinel"])
    }

    @Test("웹 주소가 아닌 QR은 안내만 하고 내용을 보내지 않는다", arguments: [
        ("otpauth://totp/Example:user?secret=ABC", NonWebGuidance.unsupportedBrand),
        ("com.example.app:8080/oauth?code=SECRET", .invalidURL),
        ("my.secret.password", .invalidURL)
    ])
    func nonWebContent_sendsNothing(qrCodeString: String, guidance: NonWebGuidance) async {
        let reportRepository = RecordingReportRepository()
        let dumpRepository = RecordingDumpRepository()
        let client = makeClient(
            scanRepository: FailingScanRepository(),
            dumpRepository: dumpRepository,
            reportRepository: reportRepository
        )

        do {
            _ = try await client.parse(qrCodeString)
            Issue.record("안내 오류가 필요합니다.")
        } catch {
            #expect(NonWebGuidance(error) == guidance)
        }
        // 알림은 병렬이라 뒤이은 알림이 먼저 도착할 수 있습니다. dump는 예약한 순서대로 처리하므로, dump도 남기는 원인으로 확인합니다.
        await client.reportFailure(qrCodeString, .unexpectedStructure, nil, nil)
        await ignoreError { _ = try await client.parse("https://example.com/sentinel") }

        #expect(await reportRepository.waitForReportCount(1))
        #expect(await dumpRepository.waitForUploadCount(1))
        #expect(await reportRepository.reports.map(\.sourceURL.lastPathComponent) == ["sentinel"])
        #expect(await dumpRepository.fetchedURLs.map(\.lastPathComponent) == ["sentinel"])
    }

    @Test("스킴이 빠진 신규 브랜드 주소도 전체 주소를 담아 알린다")
    func unsupportedBrandWithoutScheme_reportsFullURL() async {
        let reportRepository = RecordingReportRepository()
        let client = makeClient(
            scanRepository: FailingScanRepository(),
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository
        )

        await ignoreError { _ = try await client.parse("newbrand.example.com/photo/123?token=a") }

        #expect(await reportRepository.waitForReportCount(1))
        #expect(await reportRepository.reports.map(\.sourceURL.absoluteString) == ["https://newbrand.example.com/photo/123?token=a"])
    }

    @Test("알림 전송에 실패하면 한 번 다시 보낸다")
    func reportFailure_retriesOnce() async {
        let reportRepository = RecordingReportRepository(failureCount: 1)
        let client = makeClient(
            scanRepository: FailingScanRepository(),
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository
        )

        await ignoreError { _ = try await client.parse("https://unsupported.example.com/qr") }

        #expect(await reportRepository.waitForReportCount(1))
        #expect(await reportRepository.attemptCount == 2)
    }

    @Test("다시 보내도 실패한 알림은 다음 스캔에서 보낸다")
    func reportFailure_releasesReservationAfterRetryFails() async {
        let reportRepository = RecordingReportRepository(failureCount: 2)
        let client = makeClient(
            scanRepository: FailingScanRepository(),
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository
        )

        for _ in 0..<100 {
            guard await reportRepository.reports.isEmpty else { break }
            await ignoreError { _ = try await client.parse("https://unsupported.example.com/qr") }
            try? await Task.sleep(for: .milliseconds(1))
        }

        #expect(await reportRepository.waitForReportCount(1))
        #expect(await reportRepository.attemptCount == 3)
    }

    @Test("주소 해석 뒤의 실패는 QR 주소의 브랜드와 함께 알린다")
    func reportFailure_attachesBrand() async {
        let reportRepository = RecordingReportRepository()
        let client = makeClient(
            scanRepository: SupportedScanRepository(),
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository
        )

        await client.reportFailure("https://supported.example.com/qr", Self.webViewFailure, nil, nil)

        #expect(await reportRepository.waitForReportCount(1))
        #expect(await reportRepository.reports.first?.brand == .monoMansion)
    }

    @Test("사진 대신 받은 데이터가 HTML일 때만 QR 페이지 대신 그 내용을 남긴다", arguments: [
        ("text/html", 0), ("application/json", 1)
    ])
    func reportFailure_dumpsReceivedHTML(mimeType: String, expectedFetchCount: Int) async throws {
        let dumpRepository = RecordingDumpRepository()
        let client = makeClient(scanRepository: SupportedScanRepository(), dumpRepository: dumpRepository)
        let received = QRCodeWebDownload(
            data: Data("received".utf8),
            sourceURL: try #require(URL(string: "https://cdn.example.com/photo")),
            mimeType: mimeType,
            textEncodingName: nil
        )

        await client.reportFailure("https://supported.example.com/qr", .invalidImage, nil, received)

        #expect(await dumpRepository.waitForUploadCount(1))
        #expect(await dumpRepository.fetchCount == expectedFetchCount)
        #expect(await dumpRepository.uploadedDocuments.contains { $0.data == received.data } == received.isHTML)
    }

    @Test("받은 HTML로 문서를 만들 수 없으면 QR 페이지라도 남긴다")
    func reportFailure_fallsBackToPageDump() async throws {
        let dumpRepository = RecordingDumpRepository(rejectsReceivedHTML: true)
        let client = makeClient(scanRepository: SupportedScanRepository(), dumpRepository: dumpRepository)
        let received = QRCodeWebDownload(
            data: Data("received".utf8),
            sourceURL: try #require(URL(string: "https://cdn.example.com/photo")),
            mimeType: "text/html",
            textEncodingName: "unknown"
        )

        await client.reportFailure("https://supported.example.com/qr", .invalidImage, nil, received)

        #expect(await dumpRepository.waitForUploadCount(1))
        #expect(await dumpRepository.fetchCount == 1)
    }

    @Test("같은 상태 코드라도 실패한 요청이 다르면 따로 알린다")
    func parseSupportedBrandFailure_distinguishesFailedRequest() async {
        let reportRepository = RecordingReportRepository()
        let scanRepository = FailingScanRepository { url in
            let stage: QRParsingFailure.FailedRequest.Stage = url.lastPathComponent == "page" ? .page : .image
            return QRParsingFailure(
                brand: .life4cut,
                reason: .httpStatus(403),
                request: .init(stage: stage, host: "example.com"),
                guidance: .imageDownloadFailed
            )
        }
        let client = makeClient(
            scanRepository: scanRepository,
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository
        )

        for path in ["image", "page"] {
            await ignoreError { _ = try await client.parse("https://example.com/\(path)") }
        }

        #expect(await reportRepository.waitForReportCount(2))
        #expect(Set(await reportRepository.reports.map(\.request?.stage)) == [.image, .page])
    }

    @Test("만료로 보이는 실패는 앱을 다시 실행해도 알림과 dump를 하루 한 번만 보낸다")
    func expiredFailure_reportsOncePerDay() async {
        let reportRepository = RecordingReportRepository()
        let dumpRepository = RecordingDumpRepository()
        let historyRepository = InMemoryHistoryRepository()
        let scanRepository = FailingScanRepository { url in
            guard url.lastPathComponent == "expired" else { return FailingScanRepository.unsupportedBrand }
            return Self.expiredFailure
        }
        func makeRelaunchedClient() -> QRScannerClient {
            makeClient(
                scanRepository: scanRepository,
                dumpRepository: dumpRepository,
                reportRepository: reportRepository,
                historyRepository: historyRepository
            )
        }

        await ignoreError { _ = try await makeRelaunchedClient().parse("https://example.com/expired") }
        // 알림과 dump의 기록이 모두 남을 때까지 기다립니다.
        #expect(await historyRepository.waitForSentCount(2))
        let relaunchedClient = makeRelaunchedClient()
        await ignoreError { _ = try await relaunchedClient.parse("https://example.com/expired") }
        await ignoreError { _ = try await relaunchedClient.parse("https://example.com/sentinel") }

        #expect(await reportRepository.waitForReportCount(2))
        #expect(await reportRepository.reports.map(\.reason) == [.httpStatus(404), .unsupportedBrand])
        #expect(await dumpRepository.waitForUploadCount(2))
        #expect(await dumpRepository.fetchedURLs.map(\.lastPathComponent) == ["expired", "sentinel"])
    }

    @Test("알림을 보낸 뒤 dump만 실패했으면 같은 날 dump만 다시 시도한다")
    func expiredFailure_retriesOnlyFailedDump() async {
        let reportRepository = RecordingReportRepository()
        let dumpRepository = RecordingDumpRepository(preparationFailureCount: 1)
        let historyRepository = InMemoryHistoryRepository()
        let client = makeClient(
            scanRepository: FailingScanRepository { _ in Self.expiredFailure },
            dumpRepository: dumpRepository,
            reportRepository: reportRepository,
            historyRepository: historyRepository
        )

        await ignoreError { _ = try await client.parse("https://example.com/expired") }
        #expect(await historyRepository.waitForSentCount(1))
        #expect(await dumpRepository.waitForFetchCount(1))
        for _ in 0..<100 {
            guard await dumpRepository.uploadCount == 0 else { break }
            await ignoreError { _ = try await client.parse("https://example.com/expired") }
            try? await Task.sleep(for: .milliseconds(1))
        }

        #expect(await dumpRepository.waitForUploadCount(1))
        #expect(await dumpRepository.fetchCount == 2)
        #expect(await reportRepository.attemptCount == 1)
    }

    @Test("앱이 날짜를 넘겨 실행 중이면 만료로 보이는 실패만 다음 날 다시 알린다")
    func runningPastMidnight_reportsOnlyDailyLimitedFailureAgain() async {
        let now = LockIsolated(Date(timeIntervalSince1970: 1_800_000_000))
        let reportRepository = RecordingReportRepository()
        let dumpRepository = RecordingDumpRepository()
        let historyRepository = InMemoryHistoryRepository(now: { now.value })
        let client = makeClient(
            scanRepository: FailingScanRepository { url in
                url.lastPathComponent == "expired" ? Self.expiredFailure : FailingScanRepository.unsupportedBrand
            },
            dumpRepository: dumpRepository,
            reportRepository: reportRepository,
            historyRepository: historyRepository,
            now: { now.value }
        )

        for path in ["unsupported", "expired"] {
            await ignoreError { _ = try await client.parse("https://example.com/\(path)") }
        }
        #expect(await reportRepository.waitForReportCount(2))
        #expect(await dumpRepository.waitForUploadCount(2))
        #expect(await historyRepository.waitForSentCount(2))

        now.withValue { $0 += 24 * 60 * 60 }
        for path in ["unsupported", "expired", "sentinel"] {
            await ignoreError { _ = try await client.parse("https://example.com/\(path)") }
        }

        #expect(await reportRepository.waitForReportCount(4))
        #expect(await dumpRepository.waitForUploadCount(4))
        let reportedPaths = await reportRepository.reports.map(\.sourceURL.lastPathComponent)
        #expect(reportedPaths.sorted() == ["expired", "expired", "sentinel", "unsupported"])
        #expect(await dumpRepository.fetchedURLs.map(\.lastPathComponent) == ["unsupported", "expired", "expired", "sentinel"])
    }

    @Test("거절된 알림은 다시 보내지 않는다")
    func rejectedReport_isNotRetried() async {
        let reportRepository = RecordingReportRepository(failureCount: 1, error: QRCodeFailureReportError.rejected(statusCode: 404))
        let client = makeClient(
            scanRepository: FailingScanRepository(),
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository
        )

        await ignoreError { _ = try await client.parse("https://example.com/rejected") }
        #expect(await reportRepository.waitForAttemptCount(1))
        await ignoreError { _ = try await client.parse("https://example.com/rejected") }
        await ignoreError { _ = try await client.parse("https://example.com/sentinel") }

        #expect(await reportRepository.waitForReportCount(1))
        #expect(await reportRepository.attemptCount == 2)
        #expect(await reportRepository.reports.map(\.sourceURL.lastPathComponent) == ["sentinel"])
    }

    @Test("전송량 제한에 걸리면 서버가 요구한 만큼 기다려 다시 보낸다")
    func rateLimitedReport_waitsForRetryAfter() async {
        let clock = TestClock()
        let reportRepository = RecordingReportRepository(
            failureCount: 1,
            error: QRCodeFailureReportError.rateLimited(retryAfter: .seconds(10))
        )
        let client = makeClient(
            scanRepository: FailingScanRepository(),
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository,
            clock: clock
        )

        await ignoreError { _ = try await client.parse("https://example.com/limited") }
        #expect(await reportRepository.waitForAttemptCount(1))
        // 시계를 돌리기 전에 재시도 대기가 시작되도록 잠시 기다립니다.
        try? await Task.sleep(for: .milliseconds(50))
        await clock.advance(by: .seconds(9))
        #expect(await reportRepository.attemptCount == 1)

        await clock.advance(by: .seconds(1))
        #expect(await reportRepository.waitForReportCount(1))
        #expect(await reportRepository.attemptCount == 2)
    }

    @Test("한 알림이 재시도를 기다려도 다른 알림은 바로 보낸다")
    func waitingReport_doesNotBlockOthers() async {
        let reportRepository = RecordingReportRepository(failureCount: 1)
        let client = makeClient(
            scanRepository: FailingScanRepository(),
            dumpRepository: RecordingDumpRepository(),
            reportRepository: reportRepository,
            clock: TestClock()
        )

        await ignoreError { _ = try await client.parse("https://example.com/waiting") }
        #expect(await reportRepository.waitForAttemptCount(1))
        await ignoreError { _ = try await client.parse("https://example.com/next") }

        #expect(await reportRepository.waitForReportCount(1))
        #expect(await reportRepository.reports.map(\.sourceURL.lastPathComponent) == ["next"])
    }
}

extension QRCodeScannerClientTests {
    enum NonWebGuidance: Sendable {
        case invalidURL
        case unsupportedBrand

        init?(_ error: any Error) {
            switch error as? QRParseError {
            case .invalidURL: self = .invalidURL
            case .unsupportedBrand: self = .unsupportedBrand
            default: return nil
            }
        }
    }
}

private extension QRCodeScannerClientTests {
    static let expiredFailure = QRParsingFailure(
        brand: .life4cut,
        reason: .httpStatus(404),
        request: nil,
        guidance: .imageDownloadFailed
    )
    static let webViewFailure = QRParsingFailure.Reason.webViewDownloadFailed(domain: "WKErrorDomain", code: 4)

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    func makeClient(
        scanRepository: any QRCodeScanRepository,
        dumpRepository: any QRCodeDumpRepository,
        reportRepository: any QRCodeFailureReportRepository = RecordingReportRepository(),
        historyRepository: any QRCodeFailureReportHistoryRepository = InMemoryHistoryRepository(),
        clock: any Clock<Duration> = ImmediateClock(),
        now: @escaping @Sendable () -> Date = { Date(timeIntervalSince1970: 1_800_000_000) }
    ) -> QRScannerClient {
        return withDependencies {
            $0.qrCodeScanRepository = scanRepository
            $0.qrCodeDumpRepository = dumpRepository
            $0.qrCodeFailureReportRepository = reportRepository
            $0.qrCodeFailureReportHistoryRepository = historyRepository
            $0.continuousClock = clock
            $0.date = DateGenerator(now)
            $0.calendar = Self.calendar
        } operation: {
            QRScannerClient.makeLiveValue()
        }
    }

    func ignoreError(_ operation: () async throws -> Void) async {
        do { try await operation() } catch {}
    }
}

private struct FailingScanRepository: QRCodeScanRepository {
    static let unsupportedBrand = QRParsingFailure(brand: nil, reason: .unsupportedBrand, request: nil, guidance: .unsupportedBrand)

    private let failure: @Sendable (URL) -> QRParsingFailure

    init(failure: @escaping @Sendable (URL) -> QRParsingFailure = { _ in Self.unsupportedBrand }) {
        self.failure = failure
    }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        throw failure(qrCodeURL)
    }

    func brand(for qrCodeURL: URL) -> QRCodeBrand? { failure(qrCodeURL).brand }
}

private struct SupportedScanRepository: QRCodeScanRepository {
    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        ParsedQRResult(brand: .monoMansion, originalImage: Data([0x01]))
    }

    func brand(for qrCodeURL: URL) -> QRCodeBrand? { .monoMansion }
}

private actor RecordingReportRepository: QRCodeFailureReportRepository {
    private var failureCount: Int
    private let error: any Error
    private(set) var attemptCount = 0
    private(set) var reports: [QRCodeFailureReport] = []

    init(failureCount: Int = 0, error: any Error = TestError.sendingFailed) {
        self.failureCount = failureCount
        self.error = error
    }

    func send(_ report: QRCodeFailureReport) async throws {
        attemptCount += 1
        guard failureCount == 0 else {
            failureCount -= 1
            throw error
        }
        reports.append(report)
    }

    func waitForAttemptCount(_ expectedCount: Int) async -> Bool {
        for _ in 0..<1_000 {
            guard attemptCount < expectedCount else { return true }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return attemptCount >= expectedCount
    }

    func waitForReportCount(_ expectedCount: Int) async -> Bool {
        for _ in 0..<1_000 {
            guard reports.count < expectedCount else { return true }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return reports.count >= expectedCount
    }
}

/// 앱을 다시 실행해도 남는 저장소의 대역입니다. 하루가 지난 기록은 보내지 않은 것으로 봅니다.
private actor InMemoryHistoryRepository: QRCodeFailureReportHistoryRepository {
    private let now: @Sendable () -> Date
    private var sentReports: [(delivery: QRCodeFailureReportDelivery, report: QRCodeFailureReport, sentAt: Date)] = []

    init(now: @escaping @Sendable () -> Date = { .distantPast }) { self.now = now }

    func hasSentToday(_ delivery: QRCodeFailureReportDelivery, for report: QRCodeFailureReport) -> Bool {
        sentReports.contains {
            $0.delivery == delivery && $0.report == report && now().timeIntervalSince($0.sentAt) < 24 * 60 * 60
        }
    }

    func markSent(_ delivery: QRCodeFailureReportDelivery, for report: QRCodeFailureReport) {
        sentReports.append((delivery, report, now()))
    }

    func waitForSentCount(_ expectedCount: Int) async -> Bool {
        for _ in 0..<1_000 {
            guard sentReports.count < expectedCount else { return true }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return sentReports.count >= expectedCount
    }
}

private actor RecordingDumpRepository: QRCodeDumpRepository {
    private let operationDelay: Duration?
    private let rejectsReceivedHTML: Bool
    private var preparationFailureCount: Int
    private(set) var fetchCount = 0
    private(set) var ticketCount = 0
    private(set) var uploadCount = 0
    private(set) var maximumConcurrentOperationCount = 0
    private(set) var fetchedURLs: [URL] = []
    private(set) var uploadedDocuments: [QRCodeDumpDocument] = []
    private var concurrentOperationCount = 0

    init(operationDelay: Duration? = nil, preparationFailureCount: Int = 0, rejectsReceivedHTML: Bool = false) {
        self.rejectsReceivedHTML = rejectsReceivedHTML
        self.operationDelay = operationDelay
        self.preparationFailureCount = preparationFailureCount
    }

    func prepareHTMLDocument(from sourceURL: URL) async throws -> QRCodeDumpDocument {
        fetchCount += 1
        fetchedURLs.append(sourceURL)
        guard preparationFailureCount == 0 else {
            preparationFailureCount -= 1
            throw TestError.preparationFailed
        }

        concurrentOperationCount += 1
        maximumConcurrentOperationCount = max(maximumConcurrentOperationCount, concurrentOperationCount)
        defer { concurrentOperationCount -= 1 }
        if let operationDelay { try await Task.sleep(for: operationDelay) }
        return QRCodeDumpDocument(data: Data("<html></html>".utf8))
    }

    nonisolated func makeHTMLDocument(from received: QRCodeWebDownload, sourceURL: URL) throws -> QRCodeDumpDocument {
        guard rejectsReceivedHTML == false else { throw TestError.preparationFailed }
        return QRCodeDumpDocument(data: received.data)
    }

    func issueUploadTicket() async throws -> QRCodeDumpUploadTicket {
        ticketCount += 1
        return QRCodeDumpUploadTicket(
            method: "PUT",
            uploadTicket: "https://example.com/upload",
            contentType: "text/html; charset=utf-8"
        )
    }

    func upload(_ document: QRCodeDumpDocument, with ticket: QRCodeDumpUploadTicket) async throws {
        uploadCount += 1
        uploadedDocuments.append(document)
    }

    func waitForUploadCount(_ expectedCount: Int) async -> Bool {
        for _ in 0..<1_000 {
            guard uploadCount < expectedCount else { return true }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return uploadCount >= expectedCount
    }

    func waitForFetchCount(_ expectedCount: Int) async -> Bool {
        for _ in 0..<1_000 {
            guard fetchCount < expectedCount else { return true }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return fetchCount >= expectedCount
    }

}

private enum TestError: Error {
    case preparationFailed
    case sendingFailed
}
