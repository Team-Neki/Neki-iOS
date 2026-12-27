//
//  DefaultReceivedPhotoRepositoryTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/4/26.
//

import Dependencies
import Foundation
import Testing
@testable import Neki_iOS

struct DefaultReceivedPhotoRepositoryTests {
    private let imageData = Data([0xFF, 0xD8, 0xFF, 0xE0])

    @Test("로그인 정보 없이 토큰으로 사진 원본과 만료 시각을 받는다")
    func fetchPhoto_returnsOriginalDataAndExpiration() async throws {
        let networkProvider = ReceivedPhotoNetworkProviderStub(
            statusCode: 200,
            headers: ["X-Share-Expires-At": "2026-12-11T01:20:00+09:00"],
            data: imageData
        )

        let photo = try await makeRepository(networkProvider).fetchPhoto(token: "token-1")

        let endpoint = try #require(await networkProvider.endpoints.first)
        #expect(endpoint.path == "media/shares/token-1")
        #expect(endpoint.method == .get)
        #expect(endpoint.authorizationType == .none)
        #expect(photo.imageData == imageData)
        #expect(photo.expiresAt == (try ServerDateCodec().decode("2026-12-10T16:20:00Z")))
    }

    @Test("서버가 만료 시각을 알려 주지 않아도 사진은 받는다", arguments: [[:], ["X-Share-Expires-At": "알 수 없음"]])
    func fetchPhoto_withoutExpiration_returnsPhoto(headers: [String: String]) async throws {
        let networkProvider = ReceivedPhotoNetworkProviderStub(statusCode: 200, headers: headers, data: imageData)

        let photo = try await makeRepository(networkProvider).fetchPhoto(token: "token-1")

        #expect(photo == ReceivedPhoto(imageData: imageData, expiresAt: nil))
    }

    @Test("공유 링크의 토큰은 요청 주소에만 쓰고 로그에는 남기지 않는다")
    func fetchPhoto_doesNotLogToken() throws {
        let endpoint = ReceivedPhotoEndpoint(token: "token-1")
        let url = try #require(try endpoint.asURLRequest().url)

        #expect(url.absoluteString.hasSuffix("media/shares/token-1"))
        #expect(endpoint.networkLogPolicy.loggedAddress(of: url).hasSuffix("media/shares/<redacted>"))
    }

    @Test("없거나 만료된 링크는 더 볼 수 없는 링크로 알린다", arguments: [404, 410])
    func fetchPhoto_whenLinkIsGone_throwsLinkUnavailable(statusCode: Int) async {
        let networkProvider = ReceivedPhotoNetworkProviderStub(statusCode: statusCode, headers: [:], data: Data())

        await #expect(throws: ReceivedPhotoError.linkUnavailable) {
            try await makeRepository(networkProvider).fetchPhoto(token: "token-1")
        }
    }

    @Test("그 밖의 실패는 링크 문제로 보지 않는다", arguments: [403, 500])
    func fetchPhoto_whenServerFails_throwsNetworkError(statusCode: Int) async {
        let networkProvider = ReceivedPhotoNetworkProviderStub(statusCode: statusCode, headers: [:], data: Data())

        await #expect(throws: NetworkError.self) {
            try await makeRepository(networkProvider).fetchPhoto(token: "token-1")
        }
    }
}

private extension DefaultReceivedPhotoRepositoryTests {
    func makeRepository(_ networkProvider: any NetworkProvider) -> DefaultReceivedPhotoRepository {
        withDependencies {
            $0.networkProvider = networkProvider
        } operation: {
            DefaultReceivedPhotoRepository()
        }
    }
}

/// 정해 둔 원문 응답을 돌려주고 요청한 주소를 모읍니다.
private actor ReceivedPhotoNetworkProviderStub: NetworkProvider {
    private let statusCode: Int
    private let headers: [String: String]
    private let data: Data
    private(set) var endpoints: [ReceivedPhotoEndpoint] = []

    init(statusCode: Int, headers: [String: String], data: Data) {
        self.statusCode = statusCode
        self.headers = headers
        self.data = data
    }

    func request(endpoint: Endpoint) async throws -> (data: Data, response: HTTPURLResponse) {
        guard let endpoint = endpoint as? ReceivedPhotoEndpoint,
              let url = try endpoint.asURLRequest().url,
              let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: headers)
        else { throw NetworkError.responseError }
        endpoints.append(endpoint)
        return (data, response)
    }

    func requestVoid(endpoint: Endpoint) async throws {}

    func request(endpoint: Endpoint) async throws -> BaseResponseDTO<EmptyData> { throw NetworkError.responseError }

    func request<T: Decodable>(endpoint: Endpoint) async throws -> BaseResponseDTO<T> { throw NetworkError.responseError }
}
