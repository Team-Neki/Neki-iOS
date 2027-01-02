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
    func imageReceived_passesProcessedImageWithoutUploading(source: ImageSource) async throws {
        let qrCodeURL = try #require(URL(string: Self.qrCodeString))
        let download = try Self.webDownload(data: Self.originalImage, mimeType: "image/jpeg")
        let processedImage = ImageUploadEntity(data: Data([0x01]), format: .jpeg)
        let processInputs = LockIsolated<[Data]>([])
        let passedImageIDs = LockIsolated<[UUID]>([])
        let store = Store(initialState: QRCodeScanFeature.State()) {
            Reduce<QRCodeScanFeature.State, QRCodeScanFeature.Action> { _, action in
                if case let .addPhotoFromQRScanner(image) = action {
                    passedImageIDs.withValue { $0.append(image.id) }
                }
                return .none
            }
            QRCodeScanFeature()
        } withDependencies: {
            $0.qrScannerClient.parse = { _ in ParsedQRResult(brand: .life4cut, originalImage: Self.originalImage) }
            $0.qrScannerClient.isImage = { _ in true }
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
            await store.send(.webViewImageDownloadResult(.success(download), qrCodeURL: qrCodeURL)).finish()
        }

        #expect(processInputs.value == [Self.originalImage])
        #expect(passedImageIDs.value == [processedImage.id])
        #expect(store.isLoading == false)
    }

    @Test("웹뷰 다운로드가 실패하면 스캔한 주소와 함께 알린다")
    func webViewDownloadFailed_reportsScannedURL() async throws {
        let reports = try await reportedFailures(afterWebViewError: QRParseError.parsingFailed)

        #expect(reports.map(\.urlString) == [Self.qrCodeString])
        #expect(reports.map(\.reason) == [
            .webViewDownloadFailed(
                domain: (QRParseError.parsingFailed as NSError).domain,
                code: (QRParseError.parsingFailed as NSError).code
            )
        ])
    }

    @Test("웹뷰에서 받은 데이터가 이미지가 아니면 처리하지 않고 이미지 호스트와 받은 내용을 알린다")
    func webViewInvalidImage_reportsReceivedData() async throws {
        let qrCodeURL = try #require(URL(string: Self.qrCodeString))
        let received = try Self.webDownload(data: Data("<html></html>".utf8), mimeType: "text/html")
        let reports = LockIsolated<[ReportedFailure]>([])
        let store = makeStore(reports: reports) {
            $0.qrScannerClient.isImage = { _ in false }
            $0.qrScannerClient.processImage = { _ in
                Issue.record("이미지가 아닌 데이터를 처리했습니다.")
                throw QRParseError.parsingFailed
            }
        }

        await store.send(.webViewImageDownloadResult(.success(received), qrCodeURL: qrCodeURL)).finish()

        #expect(reports.value == [ReportedFailure(
            urlString: Self.qrCodeString,
            reason: .invalidImage,
            request: .init(stage: .webViewImage, host: "cdn.example.com"),
            received: received
        )])
        #expect(store.isLoading == false)
    }

    @Test("웹뷰에서 고른 이미지의 HTTP 오류는 상태 코드와 이미지 호스트를 알린다")
    func webViewImageHTTPError_reportsStatusCode() async throws {
        let url = try #require(URL(string: "https://cdn.example.com/photo.jpg"))
        let reports = try await reportedFailures(afterWebViewError: WebViewImageDownloadError(url: url, cause: .httpStatus(404)))

        #expect(reports.map(\.reason) == [.httpStatus(404)])
        #expect(reports.map(\.request) == [.init(stage: .webViewImage, host: "cdn.example.com")])
    }

    @Test("웹뷰의 통신 오류는 전략의 통신 오류와 같은 원인으로 분류한다")
    func webViewTransportError_isClassified() async throws {
        let url = try #require(URL(string: "https://cdn.example.com/photo.jpg"))
        let pageReports = try await reportedFailures(
            afterWebViewError: NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotFindHost)
        )
        let imageReports = try await reportedFailures(
            afterWebViewError: WebViewImageDownloadError(url: url, cause: .transport(URLError(.timedOut)))
        )

        #expect(pageReports.map(\.reason) == [.unreachableHost(.cannotFindHost)])
        #expect(pageReports.map(\.request) == [.init(stage: .webViewPage, host: "photoism.example")])
        #expect(imageReports.map(\.reason) == [.timedOut])
        #expect(imageReports.map(\.request) == [.init(stage: .webViewImage, host: "cdn.example.com")])
    }

    @Test("다른 QR을 읽은 뒤 늦게 온 웹뷰 결과는 웹뷰를 연 QR 주소로 알린다", arguments: [true, false])
    func lateWebViewResult_reportsOriginalURL(isDownloaded: Bool) async throws {
        let result: Result<QRCodeWebDownload, any Error> = isDownloaded
            ? .success(try Self.webDownload(data: Self.originalImage, mimeType: "image/jpeg"))
            : .failure(QRParseError.parsingFailed)
        let firstURL = try #require(URL(string: Self.qrCodeString))
        let reports = LockIsolated<[ReportedFailure]>([])
        let store = makeStore(reports: reports)

        await store.send(.codeScanned(Self.qrCodeString)).finish()
        await store.send(.openWebViewButtonTapped).finish()
        await store.send(.closeWebViewButtonTapped).finish()
        await store.send(.codeScanned("https://life4cut.example/qr")).finish()
        await store.send(.webViewImageDownloadResult(result, qrCodeURL: firstURL)).finish()

        #expect(reports.value.map(\.urlString) == [Self.qrCodeString])
    }

    @Test("받은 사진을 처리하지 못하면 알린다")
    func imageProcessingFailed_reports() async {
        let reports = LockIsolated<[ReportedFailure]>([])
        let store = Store(initialState: QRCodeScanFeature.State()) {
            QRCodeScanFeature()
        } withDependencies: {
            $0.qrScannerClient.parse = { _ in ParsedQRResult(brand: .life4cut, originalImage: Self.originalImage) }
            $0.qrScannerClient.processImage = { _ in throw QRParseError.parsingFailed }
            $0.qrScannerClient.reportFailure = { urlString, reason, request, received in
                reports.withValue { $0.append(ReportedFailure(urlString: urlString, reason: reason, request: request, received: received)) }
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
        var received: QRCodeWebDownload?
    }

    static let qrCodeString = "https://photoism.example/qr"

    /// QR을 읽고 웹뷰를 연 뒤 오류가 났을 때 알린 실패입니다.
    func reportedFailures(afterWebViewError error: any Error) async throws -> [ReportedFailure] {
        let qrCodeURL = try #require(URL(string: Self.qrCodeString))
        let reports = LockIsolated<[ReportedFailure]>([])
        let store = makeStore(reports: reports)

        await store.send(.codeScanned(Self.qrCodeString)).finish()
        await store.send(.openWebViewButtonTapped).finish()
        await store.send(.webViewImageDownloadResult(.failure(error), qrCodeURL: qrCodeURL)).finish()
        return reports.value
    }

    /// 모든 QR을 웹뷰로 안내하고 사진 처리에는 실패하는 화면입니다.
    func makeStore(
        reports: LockIsolated<[ReportedFailure]>,
        overriding prepareDependencies: @escaping (inout DependencyValues) -> Void = { _ in }
    ) -> StoreOf<QRCodeScanFeature> {
        Store(initialState: QRCodeScanFeature.State()) {
            QRCodeScanFeature()
        } withDependencies: {
            $0.qrScannerClient.parse = { urlString in
                throw QRParseError.fallbackToWebView(try #require(URL(string: urlString)))
            }
            $0.qrScannerClient.isImage = { _ in true }
            $0.qrScannerClient.processImage = { _ in throw QRParseError.parsingFailed }
            $0.qrScannerClient.reportFailure = { urlString, reason, request, received in
                reports.withValue { $0.append(ReportedFailure(urlString: urlString, reason: reason, request: request, received: received)) }
            }
            prepareDependencies(&$0)
        }
    }

    static func webDownload(data: Data, mimeType: String) throws -> QRCodeWebDownload {
        QRCodeWebDownload(
            data: data,
            sourceURL: try #require(URL(string: "https://cdn.example.com/photo")),
            mimeType: mimeType,
            textEncodingName: nil
        )
    }

    /// QR로 내려받은 원본 사진입니다.
    static let originalImage = Data([0xFF, 0xD8, 0xFF, 0xD9])
}
