//
//  QRCodeScannerEndpoint.swift
//  Neki-iOS
//
//  Created by SwainYun on 3/24/26.
//

import Foundation
import os
import UniformTypeIdentifiers

public enum QRCodeScannerEndpoint {
    case notifyFailure(QRCodeFailureReport)
    case issueDumpUploadTicket
}


// MARK: - QRCodeScannerEndpoint + Endpoint

extension QRCodeScannerEndpoint: Endpoint {
    public var baseURL: String {
        switch self {
        case .notifyFailure:
            guard let webhookURLString = Bundle.main.infoDictionary?["QR_WEBHOOK_URL"] as? String else {
                Logger.data.fault("QR_WEBHOOK_URL을 번들에서 찾을 수 없음.")
                return ""
            }
            return webhookURLString
        case .issueDumpUploadTicket:
            guard let baseURLString = Bundle.main.infoDictionary?["BASE_URL"] as? String else {
                Logger.data.fault("BASE_URL을 번들에서 찾을 수 없음.")
                return ""
            }
            return baseURLString
        }
    }
    
    public var path: String {
        switch self {
        case .notifyFailure: return ""
        case .issueDumpUploadTicket: return "media/qr-dumps/upload"
        }
    }
    
    public var method: HTTPMethodType {
        switch self {
        case .notifyFailure, .issueDumpUploadTicket: return .post
        }
    }
    
    public var authorizationType: AuthorizationType {
        switch self {
        case .issueDumpUploadTicket: return .bearer
        case .notifyFailure: return .none
        }
    }
    
    public var contentType: HTTPContentType {
        switch self {
        case .notifyFailure, .issueDumpUploadTicket: return .json
        }
    }
    
    public var body: (any Encodable)? {
        switch self {
        case let .notifyFailure(report): return DiscordWebhookDTO.Request(report: report)
        case .issueDumpUploadTicket: return nil
        }
    }

    public var networkLogPolicy: NetworkLogPolicy {
        switch self {
        // 웹훅 주소의 마지막 칸과 본문의 QR 주소는 비밀 값이라 로그에 남기지 않습니다.
        case .notifyFailure: return .metadataOnlyHidingLastPath
        case .issueDumpUploadTicket: return .standard
        }
    }
}

struct QRCodeDumpDownloadEndpoint: Endpoint {
    static let maximumBodySize: Int64 = 5 * 1_024 * 1_024

    let sourceURL: URL

    var baseURL: String { sourceURL.absoluteString }
    var path: String { "" }
    var method: HTTPMethodType { .get }
    var contentType: HTTPContentType { .json }
    var body: (any Encodable)? { nil }
    var authorizationType: AuthorizationType { .none }
    var networkLogPolicy: NetworkLogPolicy { .metadataOnly }
    var responseConstraint: HTTPResponseConstraint? {
        HTTPResponseConstraint(allowedContentTypes: [.html], maximumBodySize: Self.maximumBodySize)
    }

    func asURLRequest() throws -> URLRequest {
        var request = URLRequest(url: sourceURL)
        request.httpMethod = method.rawValue
        request.allowsConstrainedNetworkAccess = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }
}

struct QRCodeDumpUploadEndpoint: Endpoint {
    let presignedURL: String
    let uploadMethod: HTTPMethodType
    let uploadContentType: String
    let uploadData: Data

    var baseURL: String { presignedURL }
    var path: String { "" }
    var method: HTTPMethodType { uploadMethod }
    var contentType: HTTPContentType { .custom(uploadContentType) }
    var body: (any Encodable)? { uploadData }
    var authorizationType: AuthorizationType { .none }
    var networkLogPolicy: NetworkLogPolicy { .metadataOnly }

    func asURLRequest() throws -> URLRequest {
        guard let url = URL(string: presignedURL) else { throw NetworkError.invalidURLError }
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.allowsConstrainedNetworkAccess = false
        request.setValue(uploadContentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = uploadData
        return request
    }
}
