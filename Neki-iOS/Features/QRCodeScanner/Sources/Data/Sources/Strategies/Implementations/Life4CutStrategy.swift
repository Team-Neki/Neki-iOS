//
//  Life4CutStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/22/26.
//

import Foundation
import os

struct Life4CutStrategy: QRCodeParsingStrategy {
    private let session: URLSessionProtocol

    var brand: QRCodeBrand { .life4cut }
    var strategyType: ParsingStrategyType { .htmlCrawling }

    init(session: URLSessionProtocol = URLSession.shared) { self.session = session }

    func canHandle(normalizedHost: String) -> Bool { QRCodeBrand.life4cut.hostKeywords.contains { normalizedHost.contains($0) } }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.debug("인생네컷 파싱 시도: \(qrCodeURL.absoluteString)")
        
        let request = URLRequest(url: qrCodeURL)
        
        let response: URLResponse
        do {
            (_, response) = try await session.data(for: request, delegate: nil)
        } catch {
            Logger.network.error("초기 연결 실패: \(error.localizedDescription)")
            throw failure(
                .init(transportError: error),
                at: .init(stage: .page, url: qrCodeURL, transportError: error),
                showing: .networkError(.networkFail)
            )
        }
        
        guard let httpResponse = response as? HTTPURLResponse,
              let finalURL = httpResponse.url,
              let components = URLComponents(url: finalURL, resolvingAgainstBaseURL: true),
              let bucket = components.queryItems?.first(where: { $0.name == "bucket" })?.value,
              let region = components.queryItems?.first(where: { $0.name == "region" })?.value,
              let folderPath = components.queryItems?.first(where: { $0.name == "folderPath" })?.value
        else {
            Logger.domain.warning("파라미터 추출 실패. 웹뷰 폴백 시도.")
            throw missingContentFailure(in: response, showing: .fallbackToWebView(qrCodeURL))
        }
        
        let imageSourceURLString = "https://\(bucket).s3.\(region).amazonaws.com\(folderPath)/image.jpg"
        guard let imageSourceURL = URL(string: imageSourceURLString) else {
            Logger.domain.error("S3 URL 생성 불가. 웹뷰 폴백 시도.")
            throw failure(.unexpectedStructure, at: .init(stage: .page, url: response.url), showing: .fallbackToWebView(qrCodeURL))
        }
        
        var imageRequest = URLRequest(url: imageSourceURL)
        imageRequest.setValue("https://download.life4cut.net", forHTTPHeaderField: "Referer")
        
        let data = try await downloadImage(
            for: imageRequest,
            using: session,
            showingOnHTTPError: .imageDownloadFailed
        )
        return ParsedQRResult(brand: brand, originalImage: data)
    }
}
