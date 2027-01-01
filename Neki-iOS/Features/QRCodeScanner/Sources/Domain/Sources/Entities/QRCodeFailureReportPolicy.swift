//
//  QRCodeFailureReportPolicy.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation

/// 실패 원인별로 팀에 알릴지, 페이지 HTML을 남길지 정합니다.
struct QRCodeFailureReportPolicy: Equatable, Sendable {
    enum Severity: Sendable {
        /// 대응이 필요한 고장입니다.
        case failure
        /// 만료나 일시적인 오류일 수 있어 확인이 필요합니다.
        case needsReview
    }

    /// `nil`이면 알리지 않습니다.
    let severity: Severity?
    let shouldDumpHTML: Bool
    /// 정상적인 만료로도 생기는 원인이라 기기마다 하루 한 번만 알립니다.
    var isLimitedToOncePerDay = false
}

extension QRCodeFailureReportPolicy {
    init(reason: QRParsingFailure.Reason) {
        switch reason {
        case .unsupportedBrand, .unexpectedStructure, .invalidImage:
            self.init(severity: .failure, shouldDumpHTML: true)
        case .unreachableHost, .webViewDownloadFailed, .imageProcessingFailed:
            self.init(severity: .failure, shouldDumpHTML: false)
        case .httpStatus(403), .httpStatus(404), .httpStatus(410), .contentUnavailable:
            self.init(severity: .needsReview, shouldDumpHTML: true, isLimitedToOncePerDay: true)
        case .httpStatus:
            self.init(severity: .needsReview, shouldDumpHTML: true)
        case .timedOut, .requestFailed:
            self.init(severity: .needsReview, shouldDumpHTML: false)
        // 웹 주소가 아닌 QR에는 Wi-Fi 비밀번호 같은 개인 정보가 있을 수 있어 알리지 않습니다.
        case .invalidURL, .offline, .networkRestricted, .cancelled, .webViewRequired:
            self.init(severity: nil, shouldDumpHTML: false)
        }
    }
}
