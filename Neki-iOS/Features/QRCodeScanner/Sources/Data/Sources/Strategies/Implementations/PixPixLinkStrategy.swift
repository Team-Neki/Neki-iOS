//
//  PixPixLinkStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 9/7/26.
//

import Foundation
import os

struct PixPixLinkStrategy: QRCodeParsingStrategy {
    private let session: URLSessionProtocol

    var brand: QRCodeBrand { .pixPixLink }
    var strategyType: ParsingStrategyType { .native }

    init(session: URLSessionProtocol = URLSession.shared) { self.session = session }

    func canHandle(normalizedHost: String) -> Bool {
        QRCodeBrand.pixPixLink.hostKeywords.contains(normalizedHost)
    }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.debug("PixPixLink 파싱 시도: \(qrCodeURL.absoluteString)")

        guard let imageSourceURL = imageSourceURL(from: qrCodeURL) else {
            Logger.domain.warning("PixPixLink 이미지 URL 생성 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, showing: .fallbackToWebView(qrCodeURL))
        }

        let data = try await downloadImage(
            for: URLRequest(url: imageSourceURL),
            using: session,
            showingOnHTTPError: .fallbackToWebView(qrCodeURL)
        )
        return ParsedQRResult(brand: brand, originalImage: data)
    }
}

private extension PixPixLinkStrategy {
    static let parameterAllowedCharacters = CharacterSet.alphanumerics.union(
        CharacterSet(charactersIn: "-_")
    )

    func imageSourceURL(from qrCodeURL: URL) -> URL? {
        guard var components = URLComponents(url: qrCodeURL, resolvingAgainstBaseURL: false),
              let queryItems = components.queryItems,
              let directory = queryItems.first(where: { $0.name == "d" })?.value,
              directory.isEmpty == false,
              directory.unicodeScalars.allSatisfy({ Self.parameterAllowedCharacters.contains($0) }),
              let identifier = queryItems.first(where: { $0.name == "i" })?.value,
              identifier.isEmpty == false,
              identifier.unicodeScalars.allSatisfy({ Self.parameterAllowedCharacters.contains($0) })
        else { return nil }

        components.scheme = "https"
        components.path = "/t/\(directory)/\(identifier).jpg"
        components.query = nil
        components.fragment = nil
        return components.url
    }
}
