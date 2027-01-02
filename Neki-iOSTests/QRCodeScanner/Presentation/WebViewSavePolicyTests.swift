//
//  WebViewSavePolicyTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 1/2/27.
//

import Foundation
import Testing
@testable import Neki_iOS

struct WebViewSavePolicyTests {
    typealias Target = WebViewSavePolicy.Target
    typealias NavigationDecision = WebViewSavePolicy.NavigationDecision
    typealias ResponseDecision = WebViewSavePolicy.ResponseDecision

    @Test("저장 방식에 맞게 이동을 처리한다", arguments: [
        ("blob:https://example.com/id", Target.mainFrame, false, NavigationDecision.save(.blob)),
        ("blob:https://example.com/id", .mainFrame, true, .download),
        ("data:image/png;base64,AQ==", .mainFrame, false, .save(.dataURL)),
        ("data:image/png;base64,AQ==", .newWindow, false, .save(.dataURL)),
        ("data:image/png;base64,AQ==", .subframe, false, .allow),
        ("data:video/mp4;base64,AQ==", .mainFrame, true, .cancel),
        ("https://example.com/photo.JPG?a=b", .mainFrame, false, .save(.image)),
        ("https://example.com/movie.mp4", .mainFrame, true, .cancel),
        ("https://example.com/photo", .mainFrame, true, .download),
        ("https://example.com/photo", .newWindow, false, .openInCurrentWebView),
        ("https://example.com/photo", .mainFrame, false, .allow),
        ("https://example.com/ad", .subframe, false, .allow),
        ("about:blank", .subframe, false, .allow),
        ("instagram://user", .newWindow, false, .cancel),
        ("itms-apps://app", .mainFrame, false, .cancel)
    ])
    func navigation_isDecided(urlString: String, target: Target, isDownload: Bool, expected: NavigationDecision) throws {
        let url = try #require(URL(string: urlString))

        #expect(WebViewSavePolicy.decision(for: url, target: target, isDownload: isDownload) == expected)
    }

    struct ResponseSample: Sendable {
        let mimeType: String
        var path = "photo"
        var disposition: String?
        var isMainFrame = true
        var canShowMIMEType = true
        let expected: ResponseDecision
    }

    @Test("응답 형식을 보고 이미지와 파일만 내려받는다", arguments: [
        ResponseSample(mimeType: "text/html", expected: .allow),
        ResponseSample(mimeType: "image/jpeg", expected: .download),
        ResponseSample(mimeType: "image/jpeg", isMainFrame: false, expected: .allow),
        ResponseSample(mimeType: "image/jpeg", disposition: "attachment; filename=a.jpg", isMainFrame: false, expected: .download),
        ResponseSample(mimeType: "application/octet-stream", canShowMIMEType: false, expected: .download),
        ResponseSample(mimeType: "application/octet-stream", isMainFrame: false, canShowMIMEType: false, expected: .allow),
        ResponseSample(mimeType: "video/mp4", expected: .allow),
        ResponseSample(mimeType: "video/mp4", disposition: "attachment", expected: .cancel),
        ResponseSample(mimeType: "application/octet-stream", path: "movie.mp4", canShowMIMEType: false, expected: .cancel)
    ])
    func response_isDecided(sample: ResponseSample) throws {
        let url = try #require(URL(string: "https://example.com/\(sample.path)"))
        var headers = ["Content-Type": sample.mimeType]
        headers["Content-Disposition"] = sample.disposition
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers))

        #expect(WebViewSavePolicy.decision(
            for: response,
            isMainFrame: sample.isMainFrame,
            canShowMIMEType: sample.canShowMIMEType
        ) == sample.expected)
    }

    @Test("앱이 막거나 옮긴 이동만 오류로 세지 않는다")
    func navigationInterruption_isDistinguished() {
        #expect(WebViewSavePolicy.isNavigationInterruption(NSError(domain: "WebKitErrorDomain", code: 102)))
        #expect(WebViewSavePolicy.isNavigationInterruption(NSError(domain: "WebKitErrorDomain", code: 204)))
        #expect(WebViewSavePolicy.isNavigationInterruption(URLError(.cancelled)))
        #expect(WebViewSavePolicy.isNavigationInterruption(URLError(.cannotFindHost)) == false)
    }
}
