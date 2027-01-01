//
//  AuraPicStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 7/19/26.
//

import Foundation
import os

struct AuraPicStrategy: QRCodeParsingStrategy {
    private enum Constants {
        static let host = "pos.aurapic.co.kr"
        static let shootDataPath = "/api/get/shoot-data"
        static let imageBasePath = "/api/data-download"
        static let imageFileName = "image.jpg"
    }

    private let session: URLSessionProtocol

    var brand: QRCodeBrand { .auraPic }
    var strategyType: ParsingStrategyType { .native }

    init(session: URLSessionProtocol = URLSession.shared) { self.session = session }

    func canHandle(normalizedHost: String) -> Bool { QRCodeBrand.auraPic.hostKeywords.contains { normalizedHost.contains($0) } }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.debug("아우라픽 파싱 시도: \(qrCodeURL.absoluteString)")

        guard let urlCode = URLComponents(url: qrCodeURL, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "s" })?
            .value,
              urlCode.isEmpty == false
        else {
            Logger.domain.warning("아우라픽 QR 토큰 추출 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, showing: .fallbackToWebView(qrCodeURL))
        }

        let (shootData, request) = try await fetchShootData(urlCode: urlCode, qrCodeURL: qrCodeURL)
        let imageSourceURL = try imageSourceURL(from: shootData.urlFolderPath, fetchedBy: request, qrCodeURL: qrCodeURL)
        return try await fetchImage(from: imageSourceURL)
    }
}


// MARK: - AuraPicStrategy + Networking

private extension AuraPicStrategy {
    /// - Returns: 촬영 데이터와, 그 데이터가 잘못되었을 때 실패로 남길 요청입니다.
    func fetchShootData(
        urlCode: String,
        qrCodeURL: URL
    ) async throws(QRParsingFailure) -> (AuraPicShootDataDTO.Item, QRParsingFailure.FailedRequest) {
        guard let endpointURL = makeURL(path: Constants.shootDataPath) else {
            Logger.domain.error("아우라픽 촬영 데이터 API URL 생성 실패.")
            throw failure(.unexpectedStructure, showing: .fallbackToWebView(qrCodeURL))
        }

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(["urlCode": urlCode])

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request, delegate: nil)
        } catch {
            Logger.network.error("아우라픽 촬영 데이터 조회 실패: \(error.localizedDescription)")
            throw requestFailure(error, requesting: endpointURL, showing: .fallbackToWebView(qrCodeURL))
        }

        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode),
              let decodedResponse = try? JSONDecoder().decode(AuraPicShootDataDTO.Response.self, from: data)
        else {
            Logger.network.warning("아우라픽 촬영 데이터 응답 해석 실패. 웹뷰 폴백.")
            throw missingContentFailure(in: response, showing: .fallbackToWebView(qrCodeURL))
        }
        let fetchedRequest = QRParsingFailure.FailedRequest(stage: .page, url: response.url)
        guard decodedResponse.result else {
            Logger.domain.notice("아우라픽 촬영 데이터 조회 결과 없음. 웹뷰 폴백.")
            throw failure(.contentUnavailable, at: fetchedRequest, showing: .fallbackToWebView(qrCodeURL))
        }
        guard let shootData = decodedResponse.datas?.first else {
            Logger.data.error("아우라픽 촬영 데이터 응답 누락. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, at: fetchedRequest, showing: .fallbackToWebView(qrCodeURL))
        }
        return (shootData, fetchedRequest)
    }

    func fetchImage(from imageSourceURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        let result: ParsedQRResult
        do {
            result = try await downloadImage(
                for: URLRequest(url: imageSourceURL),
                using: session,
                showingOnHTTPError: .imageDownloadFailed
            )
        } catch {
            // 연결이 끊긴 경우에만 네트워크 오류로 안내합니다.
            guard error.reason.isShownAsNetworkError else { throw error }
            throw failure(error.reason, at: error.request, showing: .networkError(.networkFail))
        }
        guard result.originalImage.isEmpty == false else {
            Logger.network.warning("아우라픽 이미지 응답이 비어 있음.")
            throw failure(.invalidImage, at: .init(stage: .image, url: result.imageURL), showing: .imageDownloadFailed)
        }
        return result
    }
}


// MARK: - AuraPicStrategy + URL Construction

private extension AuraPicStrategy {
    func imageSourceURL(
        from folderPath: String,
        fetchedBy request: QRParsingFailure.FailedRequest,
        qrCodeURL: URL
    ) throws(QRParsingFailure) -> URL {
        let pathComponents = folderPath.split(separator: "/")
        guard folderPath.hasPrefix("/"),
              pathComponents.isEmpty == false,
              pathComponents.contains("..") == false
        else {
            Logger.domain.error("아우라픽 이미지 경로 검증 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, at: request, showing: .fallbackToWebView(qrCodeURL))
        }

        let imagePath = "\(Constants.imageBasePath)\(folderPath)/\(Constants.imageFileName)"
        guard let imageSourceURL = makeURL(path: imagePath) else {
            Logger.domain.error("아우라픽 이미지 URL 생성 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, at: request, showing: .fallbackToWebView(qrCodeURL))
        }
        return imageSourceURL
    }

    func makeURL(path: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = Constants.host
        components.path = path
        return components.url
    }
}
