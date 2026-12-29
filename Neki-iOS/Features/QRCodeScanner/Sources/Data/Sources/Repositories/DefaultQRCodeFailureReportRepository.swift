//
//  DefaultQRCodeFailureReportRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Dependencies
import Foundation

struct DefaultQRCodeFailureReportRepository: QRCodeFailureReportRepository {
    @Dependency(\.networkProvider) private var networkProvider

    func send(_ report: QRCodeFailureReport) async throws {
        do {
            try await networkProvider.requestVoid(endpoint: QRCodeScannerEndpoint.notifyFailure(report))
        } catch let NetworkError.unknownError(underlyingError) {
            throw Self.reportError(from: underlyingError) ?? underlyingError
        }
    }
}

private extension DefaultQRCodeFailureReportRepository {
    static func reportError(from error: any Error) -> QRCodeFailureReportError? {
        guard case let NetworkError.unsuccessfulStatus(statusCode, retryAfter) = error else { return nil }
        switch statusCode {
        case 429: return .rateLimited(retryAfter: retryAfter.map { .seconds($0) })
        case 408: return nil
        case 400..<500: return .rejected(statusCode: statusCode)
        default: return nil
        }
    }
}
