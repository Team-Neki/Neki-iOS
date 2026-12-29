//
//  PhotoismStrategy.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/22/26.
//

import Foundation
import os

struct PhotoismStrategy: QRCodeParsingStrategy {
    var brand: QRCodeBrand { .photoism }
    var strategyType: ParsingStrategyType { .webView }

    func canHandle(normalizedHost: String) -> Bool { QRCodeBrand.photoism.hostKeywords.contains { normalizedHost.contains($0) } }

    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult {
        Logger.data.info("포토이즘 감지: 즉시 웹뷰 모드로 전환합니다.")
        throw failure(.webViewRequired, showing: .fallbackToWebView(qrCodeURL))
    }
}
