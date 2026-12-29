//
//  QRCodeFailureReporter.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import os

/// QR 실패를 정책에 따라 팀에 알리고 페이지 HTML을 남깁니다.
struct QRCodeFailureReporter {
    private static let retryDelay: Duration = .seconds(2)

    private let reportRepository: any QRCodeFailureReportRepository
    private let dumpRepository: any QRCodeDumpRepository
    private let clock: any Clock<Duration>
    private let notificationSession = QRCodeReportSession()
    private let dumpSession = QRCodeReportSession()

    init(
        reportRepository: any QRCodeFailureReportRepository,
        dumpRepository: any QRCodeDumpRepository,
        clock: any Clock<Duration>
    ) {
        self.reportRepository = reportRepository
        self.dumpRepository = dumpRepository
        self.clock = clock
    }

    /// 전송을 예약하고 바로 돌아옵니다.
    func report(_ report: QRCodeFailureReport) async {
        let policy = QRCodeFailureReportPolicy(reason: report.reason)
        if policy.severity != nil {
            await notificationSession.enqueueOnce(key: report.deduplicationKey) { await notify(report) }
        }
        if policy.shouldDumpHTML {
            await dumpSession.enqueueOnce(key: report.deduplicationKey) { await uploadDump(sourceURL: report.sourceURL) }
        }
    }
}


// MARK: - QRCodeFailureReporter + Notification

private extension QRCodeFailureReporter {
    /// 실패하면 잠시 뒤 한 번만 다시 보냅니다.
    func notify(_ report: QRCodeFailureReport) async -> Bool {
        do {
            try await reportRepository.send(report)
            return true
        } catch {
            Logger.network.notice("QR 실패 알림 재시도: \(error)")
        }

        do {
            try await clock.sleep(for: Self.retryDelay)
            try await reportRepository.send(report)
            return true
        } catch {
            Logger.network.error("QR 실패 알림 발송 실패: \(error)")
            return false
        }
    }
}


// MARK: - QRCodeFailureReporter + HTML Dump

private extension QRCodeFailureReporter {
    func uploadDump(sourceURL: URL) async -> Bool {
        let document: QRCodeDumpDocument
        do {
            document = try await dumpRepository.prepareHTMLDocument(from: sourceURL)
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
