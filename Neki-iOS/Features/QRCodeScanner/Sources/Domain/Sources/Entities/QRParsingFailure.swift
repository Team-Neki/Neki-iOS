//
//  QRParsingFailure.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation

/// QR에서 사진을 얻지 못한 실제 원인과, 사용자에게 보여 줄 안내를 함께 담습니다.
///
/// - Note: 같은 안내라도 원인은 다를 수 있습니다. 예를 들어 만료 안내는 HTTP 오류에도, 호스트 접속 실패에도 쓰입니다.
public struct QRParsingFailure: Error {
    public let brand: QRCodeBrand?
    public let reason: Reason
    public let guidance: QRParseError
}

extension QRParsingFailure {
    public enum Reason: Hashable, Sendable {
        case unsupportedBrand
        case invalidURL
        /// 주소, 페이지, 응답이 전략이 아는 구조와 다릅니다.
        case unexpectedStructure
        /// 내려받은 데이터가 이미지가 아닙니다.
        case invalidImage
        /// 서버가 사진이 없다고 응답했습니다. 만료와 구조 변경을 구분할 수 없습니다.
        case contentUnavailable
        case httpStatus(Int)
        case unreachableHost(URLError.Code)
        case timedOut
        case offline
        case cancelled
        /// 처음부터 웹뷰로 받는 브랜드입니다. 고장이 아닙니다.
        case webViewRequired
        case webViewDownloadFailed
        case imageProcessingFailed
    }
}

extension QRParsingFailure.Reason {
    /// 응답을 받지 못한 통신 오류를 분류합니다.
    init(transportError: any Error) {
        guard (transportError is CancellationError) == false else {
            self = .cancelled
            return
        }
        switch (transportError as? URLError)?.code {
        case .cancelled: self = .cancelled
        case .notConnectedToInternet, .networkConnectionLost: self = .offline
        case .timedOut: self = .timedOut
        case let code: self = .unreachableHost(code ?? .unknown)
        }
    }
}
