//
//  MonomansionStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/22/26.
//

import Foundation
import os

struct MonomansionStrategy: QRCodeParsingStrategy {
    private let session: URLSessionProtocol

    var brand: QRCodeBrand { .monoMansion }
    var strategyType: ParsingStrategyType { .htmlCrawling }

    init(session: URLSessionProtocol = URLSession.shared) { self.session = session }

    func canHandle(normalizedHost: String) -> Bool { QRCodeBrand.monoMansion.hostKeywords.contains { normalizedHost.contains($0) } }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.debug("모노맨션 파싱 시도: \(qrCodeURL.absoluteString)")
        
        let request = URLRequest(url: qrCodeURL)
        let htmlData: Data
        let response: URLResponse
        
        do {
            (htmlData, response) = try await session.data(for: request, delegate: nil)
        } catch {
            Logger.network.error("모노맨션 HTML 요청 실패: \(error.localizedDescription)")
            throw requestFailure(error, requesting: qrCodeURL, showing: .fallbackToWebView(qrCodeURL))
        }
        
        guard let htmlString = String(data: htmlData, encoding: .utf8) else {
            Logger.domain.warning("모노맨션 HTML 문자열 변환 실패.")
            throw failure(.unexpectedStructure, at: .init(stage: .page, url: response.url), showing: .fallbackToWebView(qrCodeURL))
        }
        
        let pattern = #"href\s*=\s*["'](https://[^"']*ncloudstorage\.com[^"']+\.jpg(?:\?[^"']*)?)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(
                in: htmlString,
                options: [],
                range: NSRange(location: 0, length: htmlString.utf16.count)
              ),
              let range = Range(match.range(at: 1), in: htmlString)
        else {
            Logger.domain.warning("모노맨션 이미지 URL 추출 실패. 웹뷰 폴백.")
            throw missingContentFailure(in: response, showing: .fallbackToWebView(qrCodeURL))
        }
        
        let imageSourceURLString = String(htmlString[range])
            .replacingOccurrences(of: "&amp;", with: "&")
        
        guard let imageSourceURL = URL(string: imageSourceURLString) else {
            Logger.domain.error("모노맨션 이미지 URL 생성 실패.")
            throw failure(.unexpectedStructure, at: .init(stage: .page, url: response.url), showing: .fallbackToWebView(qrCodeURL))
        }
        
        let data = try await downloadImage(
            for: URLRequest(url: imageSourceURL),
            using: session,
            showingOnHTTPError: .fallbackToWebView(qrCodeURL)
        )
        return ParsedQRResult(brand: brand, originalImage: data)
    }
}
