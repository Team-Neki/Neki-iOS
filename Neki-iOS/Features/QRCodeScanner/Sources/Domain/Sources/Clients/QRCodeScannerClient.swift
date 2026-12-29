//
//  QRCodeScannerClient.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/16/26.
//

import Foundation
import AVFoundation
import ComposableArchitecture

struct QRScannerClient {
    var checkAuthorizationStatus: @Sendable () -> AVAuthorizationStatus
    var requestAccess: @Sendable () async -> Bool
    var parse: @Sendable (_ qrCodeString: String, User) async throws -> ParsedQRResult
    /// QR로 받은 원본 사진을 줄여 올릴 사진으로 만듭니다. 서버에는 앨범을 고른 뒤 앨범 묻기 팝업이 올립니다.
    var processImage: @Sendable (_ data: Data) async throws -> ImageUploadEntity
    /// 주소 해석 뒤에 생긴 실패를 팀에 알립니다. 전송이 끝나기를 기다리지 않습니다.
    var reportFailure: @Sendable (_ qrCodeString: String, QRParsingFailure.Reason, QRParsingFailure.FailedRequest?, User) async -> Void
}

extension QRScannerClient: DependencyKey {
    static let liveValue = makeLiveValue()

    static func makeLiveValue() -> Self {
        QRScannerClientFactory().makeClient()
    }
}

private struct QRScannerClientFactory {
    @Dependency(\.qrCodeScanRepository) private var qrCodeScanRepository
    @Dependency(\.qrCodeDumpRepository) private var qrCodeDumpRepository
    @Dependency(\.qrCodeFailureReportRepository) private var qrCodeFailureReportRepository
    @Dependency(\.qrCodeFailureReportHistoryRepository) private var qrCodeFailureReportHistoryRepository
    @Dependency(\.continuousClock) private var clock
    @Dependency(\.date) private var date
    @Dependency(\.calendar) private var calendar

    func makeClient() -> QRScannerClient {
        let qrCodeScanRepository = qrCodeScanRepository
        let reporter = QRCodeFailureReporter(
            reportRepository: qrCodeFailureReportRepository,
            historyRepository: qrCodeFailureReportHistoryRepository,
            dumpRepository: qrCodeDumpRepository,
            clock: clock,
            date: date,
            calendar: calendar
        )

        return QRScannerClient {
            AVCaptureDevice.authorizationStatus(for: .video)
        } requestAccess: {
            await AVCaptureDevice.requestAccess(for: .video)
        } parse: { qrCodeString, user in
            guard let qrCodeURL = QRCodeWebURLParser.url(from: qrCodeString) else {
                throw QRCodeWebURLParser.guidanceForNonWebContent(qrCodeString)
            }
            do {
                return try await qrCodeScanRepository.parse(qrCodeURL)
            } catch let failure as QRParsingFailure {
                await reporter.report(QRCodeFailureReport(
                    sourceURL: qrCodeURL,
                    brand: failure.brand,
                    reason: failure.reason,
                    request: failure.request,
                    userID: user.id
                ))
                throw failure.guidance
            }
        } processImage: { data in
            let processed = await ImageDownsamplingProcessor.process(data: data)
            guard let imageData = processed?.data else { throw QRParseError.parsingFailed }
            return ImageUploadEntity(data: imageData, format: .jpeg)
        } reportFailure: { qrCodeString, reason, request, user in
            guard let qrCodeURL = QRCodeWebURLParser.url(from: qrCodeString) else { return }
            await reporter.report(QRCodeFailureReport(
                sourceURL: qrCodeURL,
                brand: qrCodeScanRepository.brand(for: qrCodeURL),
                reason: reason,
                request: request,
                userID: user.id
            ))
        }
    }
}

extension DependencyValues {
    var qrScannerClient: QRScannerClient {
        get { self[QRScannerClient.self] }
        set { self[QRScannerClient.self] = newValue }
    }
}
