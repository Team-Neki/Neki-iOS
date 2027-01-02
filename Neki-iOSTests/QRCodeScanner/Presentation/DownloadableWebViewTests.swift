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

    @Test("blob: 주소의 HTML도 막지 않고 받아 원인을 구분할 수 있게 한다", arguments: ["", "download", "target=_blank"])
    func blobHTML_isReceived(attribute: String) async throws {
        let page = try await Page(body: Self.blobLink(id: "save", attribute: attribute, content: "<p>error</p>", mimeType: "text/html"))

        let download = try #require(try await page.clickSave().first?.get())

        #expect(download.data == Data("<p>error</p>".utf8))
        #expect(download.isHTML)
        #expect(QRParsingFailure.FailedRequest(stage: .webViewImage, url: download.sourceURL).host == Page.url.host())
    }

    @Test("페이지가 누르자마자 폐기한 blob: 주소도 받는다")
    func revokedBlob_isReceived() async throws {
        let page = try await Page(body: Self.blobLink(id: "save", attribute: "download", content: "photo", mimeType: "image/png"))

        let download = try #require(try await page.run("save.click(); URL.revokeObjectURL(save.href)").first?.get())

        #expect(download.data == Data("photo".utf8))
    }

    @Test("영상은 실패로 알리지 않고, 이어서 누른 사진은 받는다", arguments: [
        ("", "video/mp4"), ("download", "video/mp4"), (#"download="movie.mp4""#, "application/octet-stream")
    ])
    func video_isIgnoredAndDoesNotBlockPhoto(attribute: String, mimeType: String) async throws {
        let page = try await Page(body: Self.blobLink(id: "video", attribute: attribute, content: "video", mimeType: mimeType)
            + Self.blobLink(id: "save", attribute: "download", content: "photo", mimeType: "image/png"))

        try await page.evaluate("video.click()")
        try await Task.sleep(for: .milliseconds(300))
        let results = try await page.clickSave()

        #expect(try results.map { try $0.get().data } == [Data("photo".utf8)])
    }

    @Test("영상을 받는 동안 누른 사진도 받는다", arguments: ["", "download"])
    func photoDuringVideo_isReceived(attribute: String) async throws {
        let page = try await Page(body: Self.blobLink(id: "video", attribute: attribute, content: "video", mimeType: "video/mp4")
            + Self.blobLink(id: "save", attribute: attribute, content: "photo", mimeType: "image/png"))

        try await page.evaluate("video.click(); setTimeout(() => save.click(), 0)")
        let results = try await page.waitForResults()

        #expect(try results.map { try $0.get().data } == [Data("photo".utf8)])
    }

    @Test("스크립트로 연 blob: 주소도 받는다")
    func scriptedBlob_isReceived() async throws {
        let page = try await Page(body: Self.blobLink(id: "save", attribute: "", content: "photo", mimeType: "image/png"))

        let results = try await page.run("location.href = save.href")

        #expect(try results.map { try $0.get().data } == [Data("photo".utf8)])
    }

    @Test("저장하는 중에 웹뷰를 닫으면 결과를 넘기지 않는다")
    func closedWhileSaving_isIgnored() async throws {
        let page = try await Page(body: #"<a id="save">저장</a>"#)

        try await page.evaluate("save.href = 'data:image/png;base64,' + 'A'.repeat(8000000); save.click()")
        page.close()
        try await Task.sleep(for: .seconds(1))

        #expect(page.receivedCount == 0)
    }

    @Test("저장을 거듭 눌러도 한 번만 받는다", arguments: [
        #"<a id="save" href="data:image/png;base64,AQID">저장</a>"#,
        blobLink(id: "save", attribute: "download", content: "photo", mimeType: "image/png")
    ])
    func repeatedSave_isReceivedOnce(body: String) async throws {
        let page = try await Page(body: body)

        let results = try await page.run("save.click(); save.click()")

        #expect(results.count == 1)
    }

    @Test("다른 앱을 여는 링크는 웹뷰를 닫거나 알리지 않는다", arguments: ["", "target=_blank"])
    func customScheme_isIgnored(attribute: String) async throws {
        let page = try await Page(body: #"<a id="app" \#(attribute) href="itms-apps://app">앱</a><a id="save" href="data:image/png;base64,AQID">저장</a>"#)

        try await page.evaluate("app.click()")
        try await Task.sleep(for: .milliseconds(300))
        let results = try await page.clickSave()

        #expect(try results.map { try $0.get().mimeType } == ["image/png"])
    }
}


// MARK: - Helpers

private extension DownloadableWebViewTests {
    nonisolated static func blobLink(id: String, attribute: String, content: String, mimeType: String) -> String {
        """
        <a id="\(id)" \(attribute)>저장</a>
        <script>\(id).href = URL.createObjectURL(new Blob(['\(content)'], { type: '\(mimeType)' }));</script>
        """
    }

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

        func clickSave() async throws -> [Result<QRCodeWebDownload, any Error>] { try await run("save.click()") }

        /// 스크립트를 실행하고 결과가 더 오지 않을 때까지 기다립니다.
        func run(_ script: String) async throws -> [Result<QRCodeWebDownload, any Error>] {
            try await evaluate(script)
            return try await waitForResults()
        }

        func waitForResults() async throws -> [Result<QRCodeWebDownload, any Error>] {
            try await waitUntil { [results] in results.value.isEmpty == false }
            try await Task.sleep(for: .milliseconds(300))
            return results.value
        }

        var receivedCount: Int { results.value.count }

        func close() { DownloadableWebView.dismantleUIView(webView, coordinator: coordinator) }

        func evaluate(_ script: String) async throws { _ = try await webView.evaluateJavaScript("\(script); 0") }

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
