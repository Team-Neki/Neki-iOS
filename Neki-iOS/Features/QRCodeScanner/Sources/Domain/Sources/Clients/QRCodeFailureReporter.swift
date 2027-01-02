//
//  QRCodeFailureReporter.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Dependencies
import Foundation
import os

/// QR 실패를 정책에 따라 팀에 알리고 페이지 HTML을 남깁니다.
struct QRCodeFailureReporter {
    private static let defaultRetryDelay: Duration = .seconds(2)
    /// 서버가 이보다 오래 기다리라고 하면 이번에는 보내지 않고 다음 스캔에 맡깁니다.
    private static let maximumRetryDelay: Duration = .seconds(60)

    private let reportRepository: any QRCodeFailureReportRepository
    private let historyRepository: any QRCodeFailureReportHistoryRepository
    private let dumpRepository: any QRCodeDumpRepository
    private let clock: any Clock<Duration>
    private let date: DateGenerator
    private let calendar: Calendar
    private let notificationSession = QRCodeReportSession(runsSerially: false)
    private let dumpSession = QRCodeReportSession(runsSerially: true)

    init(
        reportRepository: any QRCodeFailureReportRepository,
        historyRepository: any QRCodeFailureReportHistoryRepository,
        dumpRepository: any QRCodeDumpRepository,
        clock: any Clock<Duration>,
        date: DateGenerator,
        calendar: Calendar
    ) {
        self.reportRepository = reportRepository
        self.historyRepository = historyRepository
        self.dumpRepository = dumpRepository
        self.clock = clock
        self.date = date
        self.calendar = calendar
    }

    /// 전송을 예약하고 바로 돌아옵니다.
    ///
    /// - Parameter received: 사진 대신 받은 데이터입니다. HTML이면 QR 페이지를 다시 요청하지 않고 이 내용을 남깁니다.
    func report(_ report: QRCodeFailureReport, received: QRCodeWebDownload? = nil) async {
        let policy = QRCodeFailureReportPolicy(reason: report.reason)
        let key = QRCodeReportSession.Key(
            failure: report.deduplicationKey,
            day: policy.isLimitedToOncePerDay ? calendar.startOfDay(for: date.now) : nil
        )
        if policy.severity != nil, await isAlreadySent(.notification, for: report, policy: policy) == false {
            await notificationSession.enqueueOnce(key: key) { await notify(report, policy: policy) }
        }
        if policy.shouldDumpHTML, await isAlreadySent(.htmlDump, for: report, policy: policy) == false {
            await dumpSession.enqueueOnce(key: key) { await dump(report, received: received, policy: policy) }
        }
    }

    private func isAlreadySent(
        _ delivery: QRCodeFailureReportDelivery,
        for report: QRCodeFailureReport,
        policy: QRCodeFailureReportPolicy
    ) async -> Bool {
        guard policy.isLimitedToOncePerDay else { return false }
        return await historyRepository.hasSentToday(delivery, for: report)
    }
}


// MARK: - QRCodeFailureReporter + Notification

private extension QRCodeFailureReporter {
    /// 실패하면 잠시 뒤 한 번만 다시 보냅니다.
    ///
    /// - Returns: 더 시도할 필요가 없으면 `true`입니다. 거절된 알림은 다시 보내도 실패하므로 여기에 들어갑니다.
    func notify(_ report: QRCodeFailureReport, policy: QRCodeFailureReportPolicy) async -> Bool {
        do {
            do {
                try await reportRepository.send(report)
            } catch {
                guard let delay = Self.retryDelay(after: error) else { throw error }
                Logger.network.notice("QR 실패 알림 재시도: \(error)")
                try await clock.sleep(for: delay)
                try await reportRepository.send(report)
            }
            if policy.isLimitedToOncePerDay { await historyRepository.markSent(.notification, for: report) }
            return true
        } catch let QRCodeFailureReportError.rejected(statusCode) {
            Logger.network.fault("QR 실패 알림 거절: 상태코드=\(statusCode). 웹훅 설정을 확인해야 합니다.")
            return true
        } catch {
            Logger.network.error("QR 실패 알림 발송 실패: \(error)")
            return false
        }
    }

    /// 다시 보낼 때까지 기다릴 시간입니다. 다시 보내지 않을 오류이면 `nil`입니다.
    static func retryDelay(after error: any Error) -> Duration? {
        switch error as? QRCodeFailureReportError {
        case .rejected: return nil
        case let .rateLimited(retryAfter):
            let delay = retryAfter ?? defaultRetryDelay
            return delay <= maximumRetryDelay ? delay : nil
        case nil: return defaultRetryDelay
        }
    }
}


// MARK: - QRCodeFailureReporter + HTML Dump

private extension QRCodeFailureReporter {
    func dump(_ report: QRCodeFailureReport, received: QRCodeWebDownload?, policy: QRCodeFailureReportPolicy) async -> Bool {
        let isUploaded = await uploadDump(sourceURL: report.sourceURL, received: received)
        if isUploaded, policy.isLimitedToOncePerDay { await historyRepository.markSent(.htmlDump, for: report) }
        return isUploaded
    }

    func uploadDump(sourceURL: URL, received: QRCodeWebDownload?) async -> Bool {
        let document: QRCodeDumpDocument
        do {
            if let receivedDocument = makeDocument(from: received, sourceURL: sourceURL) {
                document = receivedDocument
            } else {
                document = try await dumpRepository.prepareHTMLDocument(from: sourceURL)
            }
        } catch {
            logDumpFailure(error, stage: "download", sourceURL: sourceURL)
            return false
        }

        let ticket: QRCodeDumpUploadTicket
        do {
            ticket = try await dumpRepository.issueUploadTicket()
        } catch {
            logDumpFailure(error, stage: "ticket", sourceURL: sourceURL)
            return false
        }

        do {
            try await dumpRepository.upload(document, with: ticket)
            Logger.network.info("QR HTML dump 업로드 성공: host=\(sourceURL.host() ?? "unknown"), bytes=\(document.byteCount)")
            return true
        } catch {
            logDumpFailure(error, stage: "upload", sourceURL: sourceURL)
            return false
        }
    }

    /// 받은 내용이 HTML이 아니거나 문서로 만들 수 없으면 `nil`입니다. 이때는 QR 페이지라도 남깁니다.
    func makeDocument(from received: QRCodeWebDownload?, sourceURL: URL) -> QRCodeDumpDocument? {
        guard let received, received.isHTML else { return nil }
        do {
            return try dumpRepository.makeHTMLDocument(from: received, sourceURL: sourceURL)
        } catch {
            logDumpFailure(error, stage: "received", sourceURL: sourceURL)
            return nil
        }
    }

    func logDumpFailure(_ error: Error, stage: String, sourceURL: URL) {
        let reason = dumpFailureReason(error)
        let host = sourceURL.host() ?? "unknown"
        Logger.network.error("QR HTML dump 종료: stage=\(stage), host=\(host), reason=\(reason), errorType=\(String(reflecting: type(of: error)))")
    }

    func dumpFailureReason(_ error: Error) -> String {
        guard (error is CancellationError) == false else { return "cancelled" }
        if let urlError = error as? URLError {
            guard urlError.networkUnavailableReason != .constrained else { return "constrained" }
            switch urlError.code {
            case .dataNotAllowed: return "constrained"
            case .notConnectedToInternet: return "offline"
            case .networkConnectionLost: return "connectionLost"
            case .timedOut: return "timedOut"
            case .cancelled: return "cancelled"
            default: return "urlError_\(urlError.code.rawValue)"
            }
        }
        if case let NetworkError.unknownError(underlyingError) = error {
            return dumpFailureReason(underlyingError)
        }
        if let networkError = error as? NetworkError {
            switch networkError {
            case .responseTooLarge: return "responseTooLarge"
            case .unsupportedResponseContentType: return "unsupportedContentType"
            default: return "networkError"
            }
        }
        return "unexpected"
    }
}
