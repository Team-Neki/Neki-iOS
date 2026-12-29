//
//  QRCodeFailureReportRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import Dependencies

/// 다시 보낼지 판단할 수 있는 전송 실패입니다. 그 밖의 오류는 일시적인 것으로 봅니다.
enum QRCodeFailureReportError: Error, Equatable {
    /// 요청이나 웹훅이 잘못되어 다시 보내도 실패합니다.
    case rejected(statusCode: Int)
    /// 전송량 제한에 걸렸습니다. 서버가 알려 준 시간만큼 기다려야 합니다.
    case rateLimited(retryAfter: Duration?)
}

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
