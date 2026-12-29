//
//  HaruFilmStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/6/26.
//

import Foundation
import os

struct HaruFilmStrategy: QRCodeParsingStrategy {
    private let session: URLSessionProtocol

    var brand: QRCodeBrand { .harufilm }
    var strategyType: ParsingStrategyType { .native }

    init(session: URLSessionProtocol = URLSession.shared) { self.session = session }

    func canHandle(normalizedHost: String) -> Bool { QRCodeBrand.harufilm.hostKeywords.contains { normalizedHost.contains($0) } }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.debug("하루필름 파싱 시도: \(qrCodeURL.absoluteString)")
        
        guard let host = qrCodeURL.host() else {
            Logger.domain.error("유효하지 않은 호스트")
            throw failure(.unexpectedStructure, showing: .fallbackToWebView(qrCodeURL))
        }
        
        let path = qrCodeURL.path()
        let id = path.trimmingCharacters(in: ["/", "@"])
        
        guard id.isEmpty == false else {
            Logger.domain.warning("ID 추출 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, showing: .fallbackToWebView(qrCodeURL))
        }
        
        guard let imageSourceURL = URL(string: "http://\(host)/download/album/\(id)/output/output.jpg") else {
            Logger.domain.error("이미지 URL 구성 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, showing: .fallbackToWebView(qrCodeURL))
        }
        
        let data = try await downloadImage(
            for: URLRequest(url: imageSourceURL),
            using: session,
            showingOnHTTPError: .imageDownloadFailed
        )
        return ParsedQRResult(brand: brand, originalImage: data)
    }
}
