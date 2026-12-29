//
//  DefaultQRCodeFailureReportRepositoryTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import Dependencies
import Foundation
import Testing
@testable import Neki_iOS

struct DefaultQRCodeFailureReportRepositoryTests {
    @Test("웹훅의 실패 응답을 다시 보낼지 판단할 수 있는 오류로 바꾼다", arguments: [
        (429, 3.5, QRCodeFailureReportError.rateLimited(retryAfter: .seconds(3.5))),
        (429, nil, .rateLimited(retryAfter: nil)),
        (400, nil, .rejected(statusCode: 400)),
        (404, nil, .rejected(statusCode: 404)),
        (500, nil, nil)
    ] as [(Int, TimeInterval?, QRCodeFailureReportError?)])
    func send_mapsStatusCode(statusCode: Int, retryAfter: TimeInterval?, expected: QRCodeFailureReportError?) async throws {
        let report = QRCodeFailureReport(
            sourceURL: try #require(URL(string: "https://example.com/id")),
            brand: nil,
            reason: .unsupportedBrand,
            request: nil,
            userID: 7
        )
        let repository = withDependencies {
            $0.networkProvider = FailingNetworkProvider(
                error: .unknownError(NetworkError.unsuccessfulStatus(statusCode: statusCode, retryAfter: retryAfter))
            )
        } operation: {
            DefaultQRCodeFailureReportRepository()
        }

        do {
            try await repository.send(report)
            Issue.record("전송 실패가 필요합니다.")
        } catch {
            #expect(error as? QRCodeFailureReportError == expected)
        }
    }
}

private struct FailingNetworkProvider: NetworkProvider {
    let error: NetworkError

    func requestVoid(endpoint: Endpoint) async throws { throw error }
    func request(endpoint: Endpoint) async throws -> BaseResponseDTO<EmptyData> { throw error }
    func request<T: Decodable>(endpoint: Endpoint) async throws -> BaseResponseDTO<T> { throw error }
}
