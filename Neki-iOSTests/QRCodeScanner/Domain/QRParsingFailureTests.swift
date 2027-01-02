//
//  QRParsingFailureTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct QRParsingFailureTests {
    @Test("통신 오류를 접속 불가, 기기 사정, 그 밖의 오류로 나눈다", arguments: [
        (URLError.Code.cannotFindHost, QRParsingFailure.Reason.unreachableHost(.cannotFindHost)),
        (.secureConnectionFailed, .unreachableHost(.secureConnectionFailed)),
        (.appTransportSecurityRequiresSecureConnection, .unreachableHost(.appTransportSecurityRequiresSecureConnection)),
        (.httpTooManyRedirects, .requestFailed(.httpTooManyRedirects)),
        (.badServerResponse, .requestFailed(.badServerResponse)),
        (.dataNotAllowed, .networkRestricted),
        (.notConnectedToInternet, .offline),
        (.networkConnectionLost, .requestFailed(.networkConnectionLost)),
        (.timedOut, .timedOut),
        (.cancelled, .cancelled)
    ])
    func reason_classifiesTransportError(code: URLError.Code, expected: QRParsingFailure.Reason) {
        #expect(QRParsingFailure.Reason(transportError: URLError(code)) == expected)
    }

    @Test("작업 취소는 취소로 분류한다")
    func reason_classifiesCancellation() {
        #expect(QRParsingFailure.Reason(transportError: CancellationError()) == .cancelled)
    }

    @Test("blob: 주소는 그 데이터를 만든 페이지의 호스트를 남긴다", arguments: [
        ("blob:https://Qr.example.com/id", "qr.example.com"), ("blob:null/id", nil)
    ])
    func failedRequest_readsBlobOrigin(urlString: String, expected: String?) throws {
        let url = try #require(URL(string: urlString))

        #expect(QRParsingFailure.FailedRequest(stage: .webViewImage, url: url).host == expected)
    }

    @Test("리다이렉트된 뒤 실패하면 실패한 주소의 호스트를 남긴다")
    func failedRequest_prefersFailingURL() throws {
        let requestedURL = try #require(URL(string: "https://api.example.com/id"))
        let failingURL = try #require(URL(string: "https://Download.example.com/id"))
        let error = URLError(.cannotFindHost, userInfo: [NSURLErrorFailingURLErrorKey: failingURL])

        #expect(QRParsingFailure.FailedRequest(stage: .page, url: requestedURL, transportError: error).host == "download.example.com")
        #expect(QRParsingFailure.FailedRequest(stage: .page, url: requestedURL, transportError: URLError(.cannotFindHost)).host == "api.example.com")
    }
}
