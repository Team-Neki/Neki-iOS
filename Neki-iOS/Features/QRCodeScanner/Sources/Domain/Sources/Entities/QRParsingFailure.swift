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
    /// 실패한 요청입니다. 요청을 보내기 전에 실패했거나 어느 요청인지 알 수 없으면 `nil`입니다.
    public let request: FailedRequest?
    public let guidance: QRParseError
}

extension QRParsingFailure {
    /// QR 주소와 이미지 주소의 호스트가 다른 브랜드가 많아, 실제로 실패한 요청을 따로 남깁니다.
    public struct FailedRequest: Hashable, Sendable {
        public enum Stage: Hashable, Sendable {
            /// 이미지 주소를 찾는 페이지나 API
            case page
            case image
            case webViewPage
            case webViewImage
        }

        public let stage: Stage
        public let host: String?
    }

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
        /// DNS, 연결, 보안 연결 단계에서 실패해 서버의 응답을 받지 못했습니다.
        case unreachableHost(URLError.Code)
        /// 접속 불가로 단정할 수 없는 그 밖의 통신 오류입니다.
        case requestFailed(URLError.Code)
        case timedOut
        case offline
        /// 셀룰러 데이터 차단처럼 기기 설정이나 상태가 통신을 막았습니다.
        case networkRestricted
        case cancelled
        /// 처음부터 웹뷰로 받는 브랜드입니다. 고장이 아닙니다.
        case webViewRequired
        case webViewDownloadFailed(domain: String, code: Int)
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
        case .notConnectedToInternet: self = .offline
        case .timedOut: self = .timedOut
        case .dataNotAllowed, .internationalRoamingOff, .callIsActive: self = .networkRestricted
        case let code?:
            self = Self.unreachableHostCodes.contains(code) ? .unreachableHost(code) : .requestFailed(code)
        case nil: self = .requestFailed(.unknown)
        }
    }

    /// 화면에 네트워크 오류로 안내할 원인입니다.
    ///
    /// 연결이 도중에 끊긴 오류는 기기와 서버 중 어느 쪽 문제인지 알 수 없어, 오프라인과 달리 팀에도 알립니다.
    var isShownAsNetworkError: Bool {
        self == .offline || self == .requestFailed(.networkConnectionLost)
    }
}

private extension QRParsingFailure.Reason {
    static let unreachableHostCodes: Set<URLError.Code> = [
        .cannotFindHost,
        .dnsLookupFailed,
        .cannotConnectToHost,
        .secureConnectionFailed,
        .serverCertificateHasBadDate,
        .serverCertificateUntrusted,
        .serverCertificateHasUnknownRoot,
        .serverCertificateNotYetValid,
        .appTransportSecurityRequiresSecureConnection
    ]
}

extension QRParsingFailure.FailedRequest {
    init(stage: Stage, url: URL?) {
        self.init(stage: stage, host: url?.originHost?.lowercased())
    }

    /// 리다이렉트된 뒤 실패했다면 처음 요청한 주소가 아니라 실패한 주소를 남깁니다.
    init(stage: Stage, url: URL?, transportError: any Error) {
        self.init(stage: stage, url: (transportError as? URLError)?.failingURL ?? url)
    }
}

private extension URL {
    /// `blob:https://host/id`는 안쪽 주소에 호스트가 있습니다.
    var originHost: String? {
        guard scheme?.lowercased() == "blob" else { return host() }
        return URL(string: String(absoluteString.dropFirst("blob:".count)))?.host()
    }
}
