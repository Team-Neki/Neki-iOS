//
//  PhotoSignatureCodeStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 7/26/26.
//

import Foundation
import os

struct PhotoSignatureCodeStrategy: QRCodeParsingStrategy {
    private let session: URLSessionProtocol

    var brand: QRCodeBrand { .photosignatureCode }
    var strategyType: ParsingStrategyType { .native }

    init(session: URLSessionProtocol = URLSession.shared) { self.session = session }

    func canHandle(normalizedHost: String) -> Bool {
        QRCodeBrand.photosignatureCode.hostKeywords.contains { normalizedHost.contains($0) }
    }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.debug("포토시그니처 CODE 파싱 시도: \(qrCodeURL.absoluteString)")

        guard let sessionID = sessionID(from: qrCodeURL) else {
            Logger.domain.warning("포토시그니처 CODE URL에서 sessionID 추출 실패. 웹뷰 폴백.")
            throw failure(.unexpectedStructure, showing: .fallbackToWebView(qrCodeURL))
        }

        guard let imageSourceURL = URL(
            string: "https://photosignature-asset-cdn.photosignature.workers.dev/sessions/\(sessionID)/final.jpg"
        ) else {
            Logger.domain.error("포토시그니처 CODE 이미지 URL 생성 실패.")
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

private extension PhotoSignatureCodeStrategy {
    static let sessionIDAllowedCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"
    )

    func sessionID(from qrCodeURL: URL) -> String? {
        let pathComponents = qrCodeURL.pathComponents.filter { $0 != "/" }

        guard pathComponents.count == 2,
              pathComponents[0].lowercased() == "v"
        else { return nil }

        let candidate = pathComponents[1]
        guard candidate.isEmpty == false,
              candidate.unicodeScalars.allSatisfy({ Self.sessionIDAllowedCharacters.contains($0) })
        else { return nil }

        return candidate
    }
}
