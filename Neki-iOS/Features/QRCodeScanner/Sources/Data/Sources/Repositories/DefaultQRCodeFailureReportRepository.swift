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
        try await networkProvider.requestVoid(endpoint: QRCodeScannerEndpoint.notifyFailure(report))
    }
}
