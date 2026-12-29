//
//  TheSayCheeseStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 8/26/26.
//

import Foundation
import os

struct TheSayCheeseStrategy: QRCodeParsingStrategy {
    private let session: URLSessionProtocol

    var brand: QRCodeBrand { .theSayCheese }
    var strategyType: ParsingStrategyType { .native }

    init(session: URLSessionProtocol = URLSession.shared) { self.session = session }

    func canHandle(normalizedHost: String) -> Bool {
        QRCodeBrand.theSayCheese.hostKeywords.contains(normalizedHost)
    }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.debug("더세이치즈 파싱 시도: \(qrCodeURL.absoluteString)")

        guard let imageSourceURL = imageSourceURL(from: qrCodeURL) else {
            Logger.domain.warning("더세이치즈 이미지 URL 생성 실패. 웹뷰 폴백.")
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

private extension TheSayCheeseStrategy {
    static let asciiDigitRange = UInt8(ascii: "0")...UInt8(ascii: "9")
    static let identifierAllowedCharacters = CharacterSet.alphanumerics.union(
        CharacterSet(charactersIn: "-_")
    )

    func imageSourceURL(from qrCodeURL: URL) -> URL? {
        guard let queryItems = URLComponents(
            url: qrCodeURL,
            resolvingAgainstBaseURL: false
        )?.queryItems,
              let identifier = queryItems.first(where: { $0.name == "idx" })?.value,
              identifier.isEmpty == false,
              identifier.unicodeScalars.allSatisfy({ Self.identifierAllowedCharacters.contains($0) }),
              let date = queryItems.first(where: { $0.name == "ymd" })?.value,
              date.utf8.count == 6,
              date.utf8.allSatisfy(Self.asciiDigitRange.contains),
              let baseURL = URL(string: "http://thesaycheese.co.kr")
        else { return nil }

        return baseURL
            .appending(path: "image")
            .appending(path: date)
            .appending(path: identifier)
            .appendingPathExtension("jpg")
    }
}
