//
//  QRCodeParsingStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/6/26.
//

import Foundation
import os

protocol QRCodeParsingStrategy {
    var brand: QRCodeBrand { get }
    var strategyType: ParsingStrategyType { get }
    
    func canHandle(normalizedHost: String) -> Bool
    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult
}

extension QRCodeParsingStrategy {
    func canHandle(host: String) -> Bool { canHandle(normalizedHost: host.lowercased()) }
}


// MARK: - QRCodeParsingStrategy + Failure

extension QRCodeParsingStrategy {
    func failure(
        _ reason: QRParsingFailure.Reason,
        at request: QRParsingFailure.FailedRequest? = nil,
        showing guidance: QRParseError
    ) -> QRParsingFailure {
        QRParsingFailure(brand: brand, reason: reason, request: request, guidance: guidance)
    }

    /// 페이지 요청이 실패한 경우입니다. 연결이 끊겼을 때만 네트워크 오류로 안내합니다.
    func requestFailure(_ error: any Error, requesting url: URL, showing guidance: QRParseError) -> QRParsingFailure {
        let reason = QRParsingFailure.Reason(transportError: error)
        let request = QRParsingFailure.FailedRequest(stage: .page, url: url, transportError: error)
        return failure(reason, at: request, showing: reason.isShownAsNetworkError ? .networkError(.networkFail) : guidance)
    }

    /// 페이지에서 필요한 값을 찾지 못한 경우입니다. 오류 페이지를 받았다면 구조가 바뀐 것이 아니므로 상태 코드를 남깁니다.
    func missingContentFailure(in response: URLResponse, showing guidance: QRParseError) -> QRParsingFailure {
        let reason = response.failedStatusCode.map(QRParsingFailure.Reason.httpStatus) ?? .unexpectedStructure
        return failure(reason, at: .init(stage: .page, url: response.url), showing: guidance)
    }
}


// MARK: - QRCodeParsingStrategy + Networking

extension QRCodeParsingStrategy {
    /// 이미지를 내려받습니다. 브랜드마다 안내가 달라 실패별 안내를 받습니다.
    func downloadImage(
        for request: URLRequest,
        using session: URLSessionProtocol,
        showingOnHTTPError httpErrorGuidance: QRParseError
    ) async throws(QRParsingFailure) -> ParsedQRResult {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request, delegate: nil)
        } catch {
            Logger.network.warning("\(brand.description) 이미지 요청 실패: \(error.localizedDescription)")
            throw failure(
                .init(transportError: error),
                at: .init(stage: .image, url: request.url, transportError: error),
                showing: .imageDownloadFailed
            )
        }

        if let statusCode = response.failedStatusCode {
            Logger.network.warning("\(brand.description) 이미지 다운로드 실패 (상태코드: \(statusCode))")
            throw failure(
                .httpStatus(statusCode),
                at: .init(stage: .image, url: response.url ?? request.url),
                showing: httpErrorGuidance
            )
        }
        return ParsedQRResult(brand: brand, originalImage: data, imageURL: response.url ?? request.url)
    }
}

private extension URLResponse {
    /// 성공이 아닌 HTTP 상태 코드입니다. 성공했거나 HTTP 응답이 아니면 `nil`입니다.
    var failedStatusCode: Int? {
        guard let statusCode = (self as? HTTPURLResponse)?.statusCode,
              (200..<300).contains(statusCode) == false
        else { return nil }
        return statusCode
    }
}
