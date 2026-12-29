//
//  QRCodeFailureReportRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import Dependencies

protocol QRCodeFailureReportRepository {
    func send(_ report: QRCodeFailureReport) async throws
}

private enum QRCodeFailureReportRepositoryKey: DependencyKey {
    static let liveValue: any QRCodeFailureReportRepository = DefaultQRCodeFailureReportRepository()
}

extension DependencyValues {
    var qrCodeFailureReportRepository: any QRCodeFailureReportRepository {
        get { self[QRCodeFailureReportRepositoryKey.self] }
        set { self[QRCodeFailureReportRepositoryKey.self] = newValue }
    }
}
