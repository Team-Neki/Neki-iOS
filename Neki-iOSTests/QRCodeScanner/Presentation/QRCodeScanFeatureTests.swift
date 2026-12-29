//
//  QRCodeScanFeatureTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 11/28/26.
//

import ComposableArchitecture
import Foundation
import Testing
@testable import Neki_iOS

@MainActor
struct QRCodeScanFeatureTests {
    /// QR 화면이 사진을 받는 경로입니다.
    enum ImageSource: CaseIterable {
        /// QR을 읽어 사진을 내려받습니다.
        case qrCode
        /// 직접 내려받아야 하는 브랜드라 웹뷰에서 사진을 받습니다.
        case webView
    }

    @Test("QR이나 웹뷰로 받은 사진은 줄이기만 하고 올리지 않은 채 넘긴다", arguments: ImageSource.allCases)
    func imageReceived_passesProcessedImageWithoutUploading(source: ImageSource) async {
        let processedImage = ImageUploadEntity(data: Data([0x01]), format: .jpeg)
        let processInputs = LockIsolated<[Data]>([])
        let passedImageIDs = LockIsolated<[UUID]>([])
        let store = Store(initialState: QRCodeScanFeature.State(user: .dummy)) {
            Reduce<QRCodeScanFeature.State, QRCodeScanFeature.Action> { _, action in
                if case let .addPhotoFromQRScanner(image) = action {
                    passedImageIDs.withValue { $0.append(image.id) }
                }
                return .none
            }
            QRCodeScanFeature()
        } withDependencies: {
            $0.qrScannerClient.parse = { _, _ in ParsedQRResult(brand: .life4cut, originalImage: Self.originalImage) }
            $0.qrScannerClient.processImage = { data in
                processInputs.withValue { $0.append(data) }
                return processedImage
            }
            $0.imageUploadClient.upload = { _, _ in
                Issue.record("앨범을 고르기 전에 사진을 올렸습니다.")
                return []
            }
        }

        switch source {
        case .qrCode:
            await store.send(.codeScanned("https://life4cut.example/qr")).finish()
        case .webView:
            await store.send(.webViewImageDownloadResult(.success(Self.originalImage))).finish()
        }

        #expect(processInputs.value == [Self.originalImage])
        #expect(passedImageIDs.value == [processedImage.id])
        #expect(store.isLoading == false)
    }

    @Test("웹뷰 다운로드가 실패하면 스캔한 주소와 함께 알린다")
    func webViewDownloadFailed_reportsScannedURL() async {
        let reports = await reportedFailures(afterWebViewError: QRParseError.parsingFailed)

        #expect(reports.map(\.urlString) == [Self.qrCodeString])
        #expect(reports.map(\.reason) == [
            .webViewDownloadFailed(
                domain: (QRParseError.parsingFailed as NSError).domain,
                code: (QRParseError.parsingFailed as NSError).code
            )
        ])
    }

    @Test("이미지 주소를 직접 내려받으려고 막은 페이지 이동은 알리지 않는다")
    func navigationInterruptedByPolicy_doesNotReport() async {
        let reports = await reportedFailures(afterWebViewError: NSError(domain: "WebKitErrorDomain", code: 102))

        #expect(reports.isEmpty)
    }

    @Test("웹뷰에서 고른 이미지의 HTTP 오류는 상태 코드와 이미지 호스트를 알린다")
    func webViewImageHTTPError_reportsStatusCode() async throws {
        let url = try #require(URL(string: "https://cdn.example.com/photo.jpg"))
        let reports = await reportedFailures(afterWebViewError: WebViewImageDownloadError(url: url, cause: .httpStatus(404)))

        #expect(reports.map(\.reason) == [.httpStatus(404)])
        #expect(reports.map(\.request) == [.init(stage: .webViewImage, host: "cdn.example.com")])
    }

    @Test("웹뷰의 통신 오류는 전략의 통신 오류와 같은 원인으로 분류한다")
    func webViewTransportError_isClassified() async throws {
        let url = try #require(URL(string: "https://cdn.example.com/photo.jpg"))
        let pageReports = await reportedFailures(
            afterWebViewError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotFindHost)
        )
        let imageReports = await reportedFailures(
            afterWebViewError: WebViewImageDownloadError(url: url, cause: .transport(URLError(.timedOut)))
        )

        #expect(pageReports.map(\.reason) == [.unreachableHost(.cannotFindHost)])
        #expect(pageReports.map(\.request) == [.init(stage: .webViewPage, host: "photoism.example")])
        #expect(imageReports.map(\.reason) == [.timedOut])
        #expect(imageReports.map(\.request) == [.init(stage: .webViewImage, host: "cdn.example.com")])
    }

    @Test("받은 사진을 처리하지 못하면 알린다")
    func imageProcessingFailed_reports() async {
        let reports = LockIsolated<[ReportedFailure]>([])
        let store = Store(initialState: QRCodeScanFeature.State(user: .dummy)) {
            QRCodeScanFeature()
        } withDependencies: {
            $0.qrScannerClient.parse = { _, _ in ParsedQRResult(brand: .life4cut, originalImage: Self.originalImage) }
            $0.qrScannerClient.processImage = { _ in throw QRParseError.parsingFailed }
            $0.qrScannerClient.reportFailure = { urlString, reason, request, _ in
                reports.withValue { $0.append(ReportedFailure(urlString: urlString, reason: reason, request: request)) }
            }
        }

        await store.send(.codeScanned(Self.qrCodeString)).finish()

        #expect(reports.value == [ReportedFailure(urlString: Self.qrCodeString, reason: .imageProcessingFailed, request: nil)])
        #expect(store.isLoading == false)
    }
}


// MARK: - Helpers

private extension QRCodeScanFeatureTests {
    struct ReportedFailure: Equatable {
        let urlString: String
        let reason: QRParsingFailure.Reason
        let request: QRParsingFailure.FailedRequest?
    }

    static let qrCodeString = "https://photoism.example/qr"

    /// QR을 읽고 웹뷰를 연 뒤 오류가 났을 때 알린 실패입니다.
    func reportedFailures(afterWebViewError error: any Error) async -> [ReportedFailure] {
        let reports = LockIsolated<[ReportedFailure]>([])
        let store = Store(initialState: QRCodeScanFeature.State(user: .dummy)) {
            QRCodeScanFeature()
        } withDependencies: {
            $0.qrScannerClient.parse = { urlString, _ in
                throw QRParseError.fallbackToWebView(try #require(URL(string: urlString)))
            }
            $0.qrScannerClient.reportFailure = { urlString, reason, request, _ in
                reports.withValue { $0.append(ReportedFailure(urlString: urlString, reason: reason, request: request)) }
            }
        }

        await store.send(.codeScanned(Self.qrCodeString)).finish()
        await store.send(.openWebViewButtonTapped).finish()
        await store.send(.webViewImageDownloadResult(.failure(error))).finish()
        return reports.value
    }

    /// QR로 내려받은 원본 사진입니다.
    static let originalImage = Data([0xFF, 0xD8, 0xFF, 0xD9])
}
