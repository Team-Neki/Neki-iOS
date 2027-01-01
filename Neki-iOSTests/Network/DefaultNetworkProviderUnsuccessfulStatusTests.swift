//
//  DefaultNetworkProviderUnsuccessfulStatusTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct DefaultNetworkProviderUnsuccessfulStatusTests {
    @Test("본문을 읽지 않는 요청의 실패 응답은 상태 코드와 대기 시간을 담아 넘긴다")
    func requestVoid_carriesStatusCodeAndRetryAfter() async {
        let provider = DefaultNetworkProvider(
            session: RateLimitedURLSession(),
            credentialBroker: DefaultNetworkCredentialBroker()
        ) { _, _ in }

        do {
            try await provider.requestVoid(endpoint: WebhookEndpointStub())
            Issue.record("429 응답이 오류 없이 끝났습니다")
        } catch let NetworkError.unknownError(NetworkError.unsuccessfulStatus(statusCode, retryAfter)) {
            #expect(statusCode == 429)
            #expect(retryAfter == 1.5)
        } catch {
            Issue.record("429 응답이 예상하지 못한 \(error)로 끝났습니다")
        }
    }
}

private struct RateLimitedURLSession: URLSessionProtocol {
    func data(for request: URLRequest, delegate: (any URLSessionTaskDelegate)?) async throws -> (Data, URLResponse) {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: ["Retry-After": "1.5"])
        else { throw URLError(.badURL) }
        return (Data(), response)
    }

    func bytes(for request: URLRequest, delegate: (any URLSessionTaskDelegate)?) async throws -> (URLSession.AsyncBytes, URLResponse) {
        throw URLError(.unsupportedURL)
    }
}

private struct WebhookEndpointStub: Endpoint {
    let contentType: HTTPContentType = .json
    let baseURL = "https://example.com"
    let path = "/webhook"
    let method: HTTPMethodType = .post
    let authorizationType: AuthorizationType = .none
    let body: (any Encodable)? = nil
}
