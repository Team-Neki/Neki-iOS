//
//  DownloadableWebViewTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 1/2/27.
//

import ComposableArchitecture
import Foundation
import Testing
import WebKit
@testable import Neki_iOS

/// 실제 웹뷰에서 저장 링크를 눌러 앱이 받는 데이터를 확인합니다.
@MainActor
struct DownloadableWebViewTests {
    @Test("data: 주소의 이미지는 페이지 주소와 함께 받는다", arguments: ["", "download", "target=_blank"])
    func dataURL_isReceived(attribute: String) async throws {
        let page = try await Page(body: #"<a id="save" \#(attribute) href="data:image/png;base64,AQID">저장</a>"#)

        let download = try #require(try await page.clickSave().first?.get())

        #expect(download == QRCodeWebDownload(
            data: Data([0x01, 0x02, 0x03]),
            sourceURL: Page.url,
            mimeType: "image/png",
            textEncodingName: nil
        ))
    }

    @Test("blob: 주소의 HTML도 막지 않고 받아 원인을 구분할 수 있게 한다")
    func blobHTML_isReceived() async throws {
        let page = try await Page(body: """
        <a id="save" download>저장</a>
        <script>save.href = URL.createObjectURL(new Blob(['<p>error</p>'], { type: 'text/html' }));</script>
        """)

        let download = try #require(try await page.clickSave().first?.get())

        #expect(download.data == Data("<p>error</p>".utf8))
        #expect(download.isHTML)
        #expect(QRParsingFailure.FailedRequest(stage: .webViewImage, url: download.sourceURL).host == Page.url.host())
    }

    @Test("내려받는 동안 저장을 다시 눌러도 한 번만 받는다")
    func repeatedSave_isReceivedOnce() async throws {
        let page = try await Page(body: #"<a id="save" href="data:image/png;base64,AQID">저장</a>"#)

        let results = try await page.clickSave(count: 2)

        #expect(results.count == 1)
    }
}


// MARK: - Helpers

private extension DownloadableWebViewTests {
    @MainActor
    final class Page {
        static let url = URL(string: "https://photoism.example/qr")!

        private let webView = WKWebView()
        private let coordinator: DownloadableWebView.Coordinator
        private let results = LockIsolated<[Result<QRCodeWebDownload, any Error>]>([])

        init(body: String) async throws {
            let results = results
            coordinator = DownloadableWebView(url: Self.url) { download in
                results.withValue { $0.append(.success(download)) }
            } onError: { error in
                results.withValue { $0.append(.failure(error)) }
            }.makeCoordinator()
            webView.navigationDelegate = coordinator
            webView.loadHTMLString("<html><body>\(body)</body></html>", baseURL: Self.url)
            try await waitUntil { [webView] in
                try await webView.evaluateJavaScript("document.readyState === 'complete' && !!document.getElementById('save')") as? Bool == true
            }
        }

        /// 저장 링크를 누르고 결과가 더 오지 않을 때까지 기다립니다.
        func clickSave(count: Int = 1) async throws -> [Result<QRCodeWebDownload, any Error>] {
            _ = try await webView.evaluateJavaScript("for (let i = 0; i < \(count); i++) document.getElementById('save').click(); 0")
            try await waitUntil { [results] in results.value.isEmpty == false }
            try await Task.sleep(for: .milliseconds(300))
            return results.value
        }

        private func waitUntil(_ condition: () async throws -> Bool) async throws {
            for _ in 0..<500 {
                if try await condition() { return }
                try await Task.sleep(for: .milliseconds(20))
            }
            throw TimedOut()
        }
    }

    struct TimedOut: Error {}
}
