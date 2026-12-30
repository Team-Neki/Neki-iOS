//
//  QRCodeFailureReportPolicyTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct QRCodeFailureReportPolicyTests {
    struct Expectation: Sendable {
        let reason: QRParsingFailure.Reason
        let severity: QRCodeFailureReportPolicy.Severity?
        let shouldDumpHTML: Bool
        var isLimitedToOncePerDay = false
    }

    @Test("원인마다 알림과 HTML 저장 여부를 정한다", arguments: [
        Expectation(reason: .unsupportedBrand, severity: .failure, shouldDumpHTML: true),
        Expectation(reason: .unexpectedStructure, severity: .failure, shouldDumpHTML: true),
        Expectation(reason: .invalidImage, severity: .failure, shouldDumpHTML: true),
        Expectation(reason: .unreachableHost(.cannotFindHost), severity: .failure, shouldDumpHTML: false),
        Expectation(reason: .webViewDownloadFailed(domain: "WKErrorDomain", code: 4), severity: .failure, shouldDumpHTML: false),
        Expectation(reason: .imageProcessingFailed, severity: .failure, shouldDumpHTML: false),
        Expectation(reason: .httpStatus(403), severity: .needsReview, shouldDumpHTML: true, isLimitedToOncePerDay: true),
        Expectation(reason: .httpStatus(404), severity: .needsReview, shouldDumpHTML: true, isLimitedToOncePerDay: true),
        Expectation(reason: .httpStatus(410), severity: .needsReview, shouldDumpHTML: true, isLimitedToOncePerDay: true),
        Expectation(reason: .httpStatus(500), severity: .needsReview, shouldDumpHTML: true),
        Expectation(reason: .contentUnavailable, severity: .needsReview, shouldDumpHTML: true, isLimitedToOncePerDay: true),
        Expectation(reason: .requestFailed(.httpTooManyRedirects), severity: .needsReview, shouldDumpHTML: false),
        Expectation(reason: .requestFailed(.networkConnectionLost), severity: .needsReview, shouldDumpHTML: false),
        Expectation(reason: .networkRestricted, severity: nil, shouldDumpHTML: false),
        Expectation(reason: .timedOut, severity: .needsReview, shouldDumpHTML: false),
        Expectation(reason: .offline, severity: nil, shouldDumpHTML: false),
        Expectation(reason: .cancelled, severity: nil, shouldDumpHTML: false),
        Expectation(reason: .webViewRequired, severity: nil, shouldDumpHTML: false),
        Expectation(reason: .invalidURL, severity: nil, shouldDumpHTML: false)
    ])
    func policy_matchesReason(expectation: Expectation) {
        let policy = QRCodeFailureReportPolicy(reason: expectation.reason)

        #expect(policy.severity == expectation.severity)
        #expect(policy.shouldDumpHTML == expectation.shouldDumpHTML)
        #expect(policy.isLimitedToOncePerDay == expectation.isLimitedToOncePerDay)
    }
}
