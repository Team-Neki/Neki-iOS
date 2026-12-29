//
//  PhotograyStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/11/26.
//

import Foundation
import os

struct PhotograyStrategy: QRCodeParsingStrategy {
    private let session: URLSessionProtocol

    var brand: QRCodeBrand { .photogray }
    var strategyType: ParsingStrategyType { .htmlCrawling }

    init(session: URLSessionProtocol = URLSession.shared) { self.session = session }

    func canHandle(normalizedHost: String) -> Bool { QRCodeBrand.photogray.hostKeywords.contains { normalizedHost.contains($0) } }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.debug("포토그레이 파싱 시도: \(qrCodeURL.absoluteString)")
        
        let request = URLRequest(url: qrCodeURL)
        
        // 1. 리다이렉트 URL 획득 시도
        let response: URLResponse
        do {
            (_, response) = try await session.data(for: request, delegate: nil)
        } catch {
            Logger.network.error("초기 네트워크 접속 실패: \(error.localizedDescription)")
            throw requestFailure(error, requesting: qrCodeURL, showing: .fallbackToWebView(qrCodeURL))
        }
        
        // 2. 파라미터 추출 및 디코딩 로직
        guard let httpResponse = response as? HTTPURLResponse,
              let finalURL = httpResponse.url,
              let components = URLComponents(url: finalURL, resolvingAgainstBaseURL: true),
              let idValue = components.queryItems?.first(where: { $0.name == "id" })?.value
        else {
            Logger.domain.warning("리다이렉트 URL에서 id 파라미터 찾기 실패. 웹뷰 폴백.")
            throw missingContentFailure(in: response, showing: .fallbackToWebView(qrCodeURL))
        }
        
        // Base64 디코딩 실패 시 폴백
        guard let data = Data(base64Encoded: idValue),
              let decodedString = String(data: data, encoding: .utf8) else {
            Logger.data.error("Base64 디코딩 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, at: .init(stage: .page, url: response.url), showing: .fallbackToWebView(qrCodeURL))
        }
        
        // 3. 디코딩된 문자열에서 sessionId 추출
        var dummyComponents = URLComponents()
        dummyComponents.query = decodedString
        
        guard let sessionID = dummyComponents.queryItems?.first(where: { $0.name == "sessionId" })?.value else {
            Logger.domain.warning("sessionId 추출 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, at: .init(stage: .page, url: response.url), showing: .fallbackToWebView(qrCodeURL))
        }
        
        // 4. 최종 이미지 URL 구성
        let imageSourceURLString = "https://pg-qr-resource.aprd.io/\(sessionID)/image.jpg"
        guard let imageSourceURL = URL(string: imageSourceURLString) else {
            Logger.domain.error("최종 이미지 URL 구성 불가.")
            throw failure(.unexpectedStructure, at: .init(stage: .page, url: response.url), showing: .fallbackToWebView(qrCodeURL))
        }
        
        // 5. 다운로드
        let imageData = try await downloadImage(
            for: URLRequest(url: imageSourceURL),
            using: session,
            showingOnHTTPError: .imageDownloadFailed
        )
        return ParsedQRResult(brand: brand, originalImage: imageData)
    }
}
