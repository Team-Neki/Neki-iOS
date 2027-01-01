//
//  QRCodeScanRepository.swift
//  Neki-iOS
//
//  Created by SwainYun on 1/6/26.
//

import Foundation
import Dependencies
import DependenciesMacros

/// QR 실패를 사용자에게 어떻게 안내할지 나타냅니다. 실제 원인은 `QRParsingFailure.Reason`에 있습니다.
public enum QRParseError: Error {
    case invalidURL
    case unsupportedBrand
    case parsingFailed
    case urlConstructionFailed
    case networkError(NetworkError)
    case imageDownloadFailed
    case fallbackToWebView(URL)
}

public protocol QRCodeScanRepository {
    func parse(_ qrCodeURL: URL) async throws(QRParsingFailure) -> ParsedQRResult
    /// 주소가 지원하는 QR 종류이면 그 종류를 반환합니다.
    func brand(for qrCodeURL: URL) -> QRCodeBrand?
}

private enum QRCodeScanRepositoryKey: DependencyKey {
    static let liveValue: QRCodeScanRepository = DefaultQRCodeScanRepository()
}

// MARK: - QRCodeScanRepository + Accessor

extension DependencyValues {
    var qrCodeScanRepository: QRCodeScanRepository {
        get { self[QRCodeScanRepositoryKey.self] }
        set { self[QRCodeScanRepositoryKey.self] = newValue }
    }
}
