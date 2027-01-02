//
//  DefaultQRCodeScanRepositoryTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct DefaultQRCodeScanRepositoryTests {
    struct BrandSample: Sendable {
        let brand: QRCodeBrand
        let urlString: String
        let httpErrorGuidance: Guidance
    }

    struct TwoStepSample: Sendable {
        let brand: QRCodeBrand
        let urlString: String
        var pageRedirectURLString: String?
        var pageBody = ""
        let imageHost: String
        let httpErrorGuidance: Guidance
        let offlineGuidance: Guidance
    }

    enum Guidance: Sendable {
        case expired
        case webView
        case network
        case unsupported
        case invalidURL
        case other
    }

    /// QR 주소만으로 이미지 주소를 만드는 브랜드입니다.
    static let nativeBrands = [
        BrandSample(brand: .harufilm, urlString: "http://haru4.mx2.co.kr/@id", httpErrorGuidance: .expired),
        BrandSample(brand: .photosignature, urlString: "http://photoqr3.kr/R/id/index.html", httpErrorGuidance: .webView),
        BrandSample(brand: .photosignature, urlString: "https://photosignature-viewer.web.app/view/id", httpErrorGuidance: .webView),
        BrandSample(brand: .photosignatureCode, urlString: "https://imagenetworks.web.app/v/id", httpErrorGuidance: .webView),
        BrandSample(brand: .theSayCheese, urlString: "http://thesaycheese.co.kr/?idx=id&ymd=260101", httpErrorGuidance: .webView),
        BrandSample(brand: .pixPixLink, urlString: "https://t.pixpixlink.com/?d=dir&i=id", httpErrorGuidance: .webView)
    ]

    @Test("이미지 요청의 HTTP 오류는 상태 코드를 남기고 기존 안내를 유지한다", arguments: nativeBrands)
    func httpError_keepsStatusCodeAndGuidance(sample: BrandSample) async throws {
        let failure = try await failure(for: sample.urlString) { _ in .http(statusCode: 404) }

        #expect(failure.brand == sample.brand)
        #expect(failure.reason == .httpStatus(404))
        #expect(Guidance(failure.guidance) == sample.httpErrorGuidance)
    }

    @Test("호스트에 접속할 수 없으면 만료로 안내하되 원인은 접속 불가로 남긴다", arguments: nativeBrands)
    func unreachableHost_keepsReason(sample: BrandSample) async throws {
        let failure = try await failure(for: sample.urlString) { _ in .error(URLError(.cannotFindHost)) }

        #expect(failure.brand == sample.brand)
        #expect(failure.reason == .unreachableHost(.cannotFindHost))
        #expect(Guidance(failure.guidance) == .expired)
    }

    @Test("이미지가 아닌 응답은 웹뷰로 안내하고 원인을 남긴다", arguments: nativeBrands)
    func invalidImage_fallsBackToWebView(sample: BrandSample) async throws {
        let failure = try await failure(for: sample.urlString) { _ in .http(body: "<html></html>") }

        #expect(failure.reason == .invalidImage)
        #expect(failure.request?.stage == .image)
        #expect(Guidance(failure.guidance) == .webView)
    }

    @Test("리다이렉트된 뒤 이미지가 아닌 응답을 받으면 마지막 이미지 호스트를 남긴다", arguments: [
        "https://imagenetworks.web.app/v/id", "https://pos.aurapic.co.kr/?s=id"
    ])
    func invalidImageAfterRedirect_keepsFinalHost(urlString: String) async throws {
        let failure = try await failure(for: urlString) { request in
            guard request.url?.pathExtension == "jpg" else {
                return .http(body: #"{"result":true,"datas":[{"urlFolderPath":"/id"}]}"#)
            }
            return .http(redirectedTo: "https://cdn.example.com/id.jpg")
        }

        #expect(failure.reason == .invalidImage)
        #expect(failure.request == .init(stage: .image, host: "cdn.example.com"))
    }

    /// 알림 여부는 달라도 화면 안내는 같아야 하는 오류입니다.
    static let connectionLossCodes: [URLError.Code] = [.notConnectedToInternet, .networkConnectionLost]

    /// 페이지나 API로 이미지 주소를 찾는 브랜드입니다.
    static let twoStepBrands = [
        TwoStepSample(
            brand: .life4cut,
            urlString: "https://api.life4cut.net/id",
            pageRedirectURLString: "https://download.life4cut.net/?bucket=photo&region=ap-northeast-2&folderPath=/id",
            imageHost: "photo.s3.ap-northeast-2.amazonaws.com",
            httpErrorGuidance: .expired,
            offlineGuidance: .expired
        ),
        TwoStepSample(
            brand: .photogray,
            urlString: "https://pgshort.aprd.io/id",
            pageRedirectURLString: "https://photogray.example/?id=\(Data("sessionId=id".utf8).base64EncodedString())",
            imageHost: "pg-qr-resource.aprd.io",
            httpErrorGuidance: .expired,
            offlineGuidance: .expired
        ),
        TwoStepSample(
            brand: .monoMansion,
            urlString: "https://qr.mono-mansion.com/id",
            pageBody: #"<a href="https://kr.object.ncloudstorage.com/photo/id.jpg">"#,
            imageHost: "kr.object.ncloudstorage.com",
            httpErrorGuidance: .webView,
            offlineGuidance: .expired
        ),
        TwoStepSample(
            brand: .auraPic,
            urlString: "https://pos.aurapic.co.kr/?s=id",
            pageBody: #"{"result":true,"datas":[{"urlFolderPath":"/id"}]}"#,
            imageHost: "pos.aurapic.co.kr",
            httpErrorGuidance: .expired,
            offlineGuidance: .network
        )
    ]

    @Test("이미지 단계의 HTTP 오류는 이미지 호스트를 남기고 브랜드별 안내를 유지한다", arguments: twoStepBrands)
    func imageHTTPError_keepsImageHostAndGuidance(sample: TwoStepSample) async throws {
        let failure = try await failure(for: sample) { .http(statusCode: 403) }

        #expect(failure.brand == sample.brand)
        #expect(failure.reason == .httpStatus(403))
        #expect(failure.request == .init(stage: .image, host: sample.imageHost))
        #expect(Guidance(failure.guidance) == sample.httpErrorGuidance)
    }

    @Test("이미지 단계에서 연결이 끊기면 브랜드별 안내를 유지한다", arguments: twoStepBrands, connectionLossCodes)
    func imageOffline_keepsGuidance(sample: TwoStepSample, code: URLError.Code) async throws {
        let failure = try await failure(for: sample) { .error(URLError(code)) }

        #expect(failure.reason == .init(transportError: URLError(code)))
        #expect(Guidance(failure.guidance) == sample.offlineGuidance)
    }

    @Test("페이지 호스트에 접속할 수 없으면 페이지 요청의 실패로 남긴다", arguments: twoStepBrands)
    func pageUnreachable_keepsPageHost(sample: TwoStepSample) async throws {
        let failure = try await failure(for: sample.urlString) { _ in .error(URLError(.cannotFindHost)) }

        #expect(failure.reason == .unreachableHost(.cannotFindHost))
        #expect(failure.request?.stage == .page)
        #expect(Guidance(failure.guidance) == (sample.brand == .life4cut ? .network : .webView))
    }

    @Test("QR 호스트와 이미지 호스트가 다르면 실패한 이미지 호스트를 남긴다")
    func unreachableImageHost_isRecorded() async throws {
        let failure = try await failure(for: "https://imagenetworks.web.app/v/id") { _ in .error(URLError(.cannotFindHost)) }

        #expect(failure.request == .init(stage: .image, host: "photosignature-asset-cdn.photosignature.workers.dev"))
    }

    @Test("페이지에서 값을 찾지 못하면 구조 변경으로 분류한다", arguments: [
        "https://api.life4cut.net/id", "https://pgshort.aprd.io/id", "https://qr.mono-mansion.com/id"
    ])
    func missingContent_isUnexpectedStructure(urlString: String) async throws {
        let failure = try await failure(for: urlString) { _ in .http(body: "<html></html>") }

        #expect(failure.reason == .unexpectedStructure)
        #expect(Guidance(failure.guidance) == .webView)
    }

    @Test("오류 페이지를 받으면 구조 변경이 아니라 HTTP 오류로 분류한다", arguments: [
        "https://api.life4cut.net/id", "https://pgshort.aprd.io/id", "https://qr.mono-mansion.com/id",
        "https://pos.aurapic.co.kr/?s=id"
    ])
    func errorPage_isHTTPError(urlString: String) async throws {
        let failure = try await failure(for: urlString) { _ in .http(statusCode: 500) }

        #expect(failure.reason == .httpStatus(500))
        #expect(Guidance(failure.guidance) == .webView)
    }

    @Test("오류 페이지에서 일부 값만 찾아도 HTTP 오류로 분류한다", arguments: [
        "https://photogray.example/?id=!", "https://photogray.example/?id=aWQ="
    ])
    func photograyErrorPageWithInvalidID_isHTTPError(redirectURLString: String) async throws {
        let failure = try await failure(for: "https://pgshort.aprd.io/id") { _ in
            .http(statusCode: 404, redirectedTo: redirectURLString)
        }

        #expect(failure.reason == .httpStatus(404))
        #expect(failure.request == .init(stage: .page, host: "photogray.example"))
        #expect(Guidance(failure.guidance) == .webView)
    }

    @Test("페이지가 오류여도 이미지 주소를 얻으면 이미지를 계속 요청한다")
    func errorPageWithImageAddress_requestsImage() async throws {
        let failure = try await failure(for: "https://api.life4cut.net/id") { request in
            guard request.url?.pathExtension != "jpg" else { return .http(statusCode: 403) }
            return .http(
                statusCode: 404,
                redirectedTo: "https://download.life4cut.net/?bucket=photo&region=ap-northeast-2&folderPath=/id"
            )
        }

        #expect(failure.reason == .httpStatus(403))
        #expect(failure.request == .init(stage: .image, host: "photo.s3.ap-northeast-2.amazonaws.com"))
    }

    @Test("아우라픽이 잘못된 이미지 경로를 주면 API 요청을 남긴다")
    func auraPicWithInvalidPath_keepsPageRequest() async throws {
        let failure = try await failure(for: "https://pos.aurapic.co.kr/?s=id") { _ in
            .http(body: #"{"result":true,"datas":[{"urlFolderPath":"invalid"}]}"#)
        }

        #expect(failure.reason == .unexpectedStructure)
        #expect(failure.request == .init(stage: .page, host: "pos.aurapic.co.kr"))
        #expect(Guidance(failure.guidance) == .webView)
    }

    @Test("페이지 요청 중 연결이 끊기면 네트워크 오류로 안내한다", arguments: [
        "https://api.life4cut.net/id", "https://pgshort.aprd.io/id", "https://qr.mono-mansion.com/id",
        "https://pos.aurapic.co.kr/?s=id"
    ], connectionLossCodes)
    func offline_showsNetworkError(urlString: String, code: URLError.Code) async throws {
        let failure = try await failure(for: urlString) { _ in .error(URLError(code)) }

        #expect(failure.reason == .init(transportError: URLError(code)))
        #expect(Guidance(failure.guidance) == .network)
    }

    @Test("아우라픽이 결과가 없다고 응답하면 사진 없음으로 분류한다")
    func auraPicWithoutResult_isContentUnavailable() async throws {
        let failure = try await failure(for: "https://pos.aurapic.co.kr/?s=id") { _ in .http(body: #"{"result":false}"#) }

        #expect(failure.brand == .auraPic)
        #expect(failure.reason == .contentUnavailable)
        #expect(Guidance(failure.guidance) == .webView)
    }

    @Test("포토이즘은 고장이 아닌 웹뷰 전환으로 분류한다")
    func photoism_requiresWebView() async throws {
        let failure = try await failure(for: "https://qr.seobuk.kr/id") { _ in .http(statusCode: 500) }

        #expect(failure.brand == .photoism)
        #expect(failure.reason == .webViewRequired)
        #expect(Guidance(failure.guidance) == .webView)
    }

    @Test("모노맨션 페이지가 이미지 주소 대신 이미지를 직접 담으면 구조 변경으로 분류한다")
    func monoMansionInlineImage_isUnexpectedStructure() async throws {
        let failure = try await failure(for: "https://qr.mono-mansion.com/id") { _ in
            .http(body: #"<a href="data:image/jpeg;base64,AQID" download>저장</a>"#)
        }

        #expect(failure.brand == .monoMansion)
        #expect(failure.reason == .unexpectedStructure)
        #expect(Guidance(failure.guidance) == .webView)
    }

    @Test("등록되지 않은 호스트는 미지원 브랜드로 분류한다")
    func unknownHost_isUnsupported() async throws {
        let failure = try await failure(for: "https://unsupported.example.com/id") { _ in .http(statusCode: 200) }

        #expect(failure.brand == nil)
        #expect(failure.reason == .unsupportedBrand)
        #expect(Guidance(failure.guidance) == .unsupported)
    }
}


// MARK: - Helpers

private extension DefaultQRCodeScanRepositoryTests {
    /// 페이지 요청은 성공하고 이미지 요청만 `imageResponse`로 응답했을 때의 실패입니다.
    func failure(
        for sample: TwoStepSample,
        imageResponse: @escaping @Sendable () -> URLSessionStub.Response
    ) async throws -> QRParsingFailure {
        try await failure(for: sample.urlString) { request in
            guard request.url?.pathExtension != "jpg" else { return imageResponse() }
            return .http(body: sample.pageBody, redirectedTo: sample.pageRedirectURLString)
        }
    }

    func failure(
        for urlString: String,
        response: @escaping @Sendable (URLRequest) -> URLSessionStub.Response
    ) async throws -> QRParsingFailure {
        let url = try #require(URL(string: urlString))
        let repository = DefaultQRCodeScanRepository(session: URLSessionStub(response: response))
        do {
            _ = try await repository.parse(url)
        } catch {
            return error
        }
        throw UnexpectedSuccess()
    }
}

private struct UnexpectedSuccess: Error {}

private extension DefaultQRCodeScanRepositoryTests.Guidance {
    init(_ error: QRParseError) {
        switch error {
        case .imageDownloadFailed: self = .expired
        case .fallbackToWebView: self = .webView
        case .networkError: self = .network
        case .unsupportedBrand: self = .unsupported
        case .invalidURL: self = .invalidURL
        default: self = .other
        }
    }
}

/// 요청마다 정해 둔 응답이나 오류를 돌려주는 대역입니다.
private struct URLSessionStub: URLSessionProtocol {
    enum Response {
        case http(statusCode: Int = 200, body: String = "", redirectedTo: String? = nil)
        case error(URLError)
    }

    let response: @Sendable (URLRequest) -> Response

    func data(for request: URLRequest, delegate: (any URLSessionTaskDelegate)?) async throws -> (Data, URLResponse) {
        switch response(request) {
        case let .error(error):
            throw error
        case let .http(statusCode, body, redirectedURLString):
            guard let url = redirectedURLString.flatMap(URL.init(string:)) ?? request.url,
                  let httpResponse = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)
            else { throw URLError(.badURL) }
            return (Data(body.utf8), httpResponse)
        }
    }

    func bytes(for request: URLRequest, delegate: (any URLSessionTaskDelegate)?) async throws -> (URLSession.AsyncBytes, URLResponse) {
        throw URLError(.unsupportedURL)
    }
}
