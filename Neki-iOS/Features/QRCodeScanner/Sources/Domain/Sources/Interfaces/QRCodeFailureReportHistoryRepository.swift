//
//  QRCodeFailureReportHistoryRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Dependencies

/// 앱을 다시 실행해도 하루 한 번만 알리도록 보낸 기록을 남깁니다.
protocol QRCodeFailureReportHistoryRepository: Sendable {
    func hasSentToday(_ report: QRCodeFailureReport) async -> Bool
    func markSent(_ report: QRCodeFailureReport) async
}

private enum QRCodeFailureReportHistoryRepositoryKey: DependencyKey {
    static let liveValue: any QRCodeFailureReportHistoryRepository = DefaultQRCodeFailureReportHistoryRepository()
}

extension DependencyValues {
    var qrCodeFailureReportHistoryRepository: any QRCodeFailureReportHistoryRepository {
        get { self[QRCodeFailureReportHistoryRepositoryKey.self] }
        set { self[QRCodeFailureReportHistoryRepositoryKey.self] = newValue }
    }
}
