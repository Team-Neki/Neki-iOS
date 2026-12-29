//
//  QRCodeFailureReport.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation

/// 팀에 알릴 QR 실패 한 건입니다. 주소로 사진을 볼 수 있어 사용자를 알 수 있는 정보는 담지 않습니다.
public struct QRCodeFailureReport: Equatable, Sendable {
    public let sourceURL: URL
    public let brand: QRCodeBrand?
    public let reason: QRParsingFailure.Reason
    public let request: QRParsingFailure.FailedRequest?
}

extension QRCodeFailureReport {
    /// 같은 실패를 거듭 알리지 않기 위한 기준입니다.
    enum DeduplicationKey: Hashable, Sendable {
        case url(URL)
        case brandFailure(QRCodeBrand, QRParsingFailure.Reason, QRParsingFailure.FailedRequest?)
    }

    /// 지원 브랜드는 고장 하나가 모든 QR에 나타나므로 브랜드, 원인, 실패한 요청으로 묶고, 그 밖에는 주소마다 알립니다.
    var deduplicationKey: DeduplicationKey {
        guard let brand else { return .url(sourceURL) }
        return .brandFailure(brand, reason, request)
    }
}
