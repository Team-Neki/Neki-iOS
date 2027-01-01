//
//  QRCodeFailureReportHistoryRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Dependencies

/// 실패 한 건에 보내는 것들입니다. 하나만 실패할 수 있어 기록을 따로 남깁니다.
enum QRCodeFailureReportDelivery: Sendable {
    case notification
    case htmlDump
}

/// 앱을 다시 실행해도 하루 한 번만 보내도록 보낸 기록을 남깁니다.
protocol QRCodeFailureReportHistoryRepository: Sendable {
    func hasSentToday(_ delivery: QRCodeFailureReportDelivery, for report: QRCodeFailureReport) async -> Bool
    func markSent(_ delivery: QRCodeFailureReportDelivery, for report: QRCodeFailureReport) async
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
