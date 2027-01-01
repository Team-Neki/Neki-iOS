//
//  DefaultQRCodeScanRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/6/26.
//

import Foundation
import ImageIO

struct DefaultQRCodeScanRepository: QRCodeScanRepository {
    private let strategies: [QRCodeParsingStrategy]

    init(session: URLSessionProtocol = URLSession.shared) {
        strategies = [
            AuraPicStrategy(session: session),
            HaruFilmStrategy(session: session),
            PhotograyStrategy(session: session),
            PhotoSignatureCodeStrategy(session: session),
            PhotoSignatureStrategy(session: session),
            Life4CutStrategy(session: session),
            MonomansionStrategy(session: session),
            TheSayCheeseStrategy(session: session),
            PixPixLinkStrategy(session: session),
            PhotoismStrategy()
        ]
    }
    
    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        guard qrCodeURL.host() != nil else {
            throw QRParsingFailure(brand: nil, reason: .invalidURL, request: nil, guidance: .invalidURL)
        }
        guard let strategy = strategy(for: qrCodeURL) else {
            throw QRParsingFailure(brand: nil, reason: .unsupportedBrand, request: nil, guidance: .unsupportedBrand)
        }

        let parsedResult = try await strategy.parse(qrCodeURL)
        guard isValidImageData(parsedResult.originalImage) else {
            throw strategy.failure(
                .invalidImage,
                at: .init(stage: .image, url: parsedResult.imageURL),
                showing: .fallbackToWebView(qrCodeURL)
            )
        }
        return parsedResult
    }

    func brand(for qrCodeURL: URL) -> QRCodeBrand? { strategy(for: qrCodeURL)?.brand }
}

private extension DefaultQRCodeScanRepository {
    func strategy(for qrCodeURL: URL) -> QRCodeParsingStrategy? {
        guard let host = qrCodeURL.host() else { return nil }
        return strategies.first { $0.brand.supports(host: host) }
    }

    func isValidImageData(_ data: Data) -> Bool {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary),
              CGImageSourceGetStatus(imageSource) == .statusComplete,
              CGImageSourceGetCount(imageSource) > .zero,
              CGImageSourceGetType(imageSource) != nil
        else { return false }

        let decodingOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 1,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(imageSource, .zero, decodingOptions as CFDictionary) != nil
    }
}
