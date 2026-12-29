//
//  DiscordWebhookDTO.swift
//  Neki-iOS
//
//  Created by SwainYun on 3/24/26.
//

import Foundation

public enum DiscordWebhookDTO {
    public struct Request: Encodable {
        struct Embed: Encodable {
            let title: String
            let description: String
            let color: Int
            let fields: [Field]
        }
        
        struct Field: Encodable {
            let name: String
            let value: String
            let inline: Bool
        }
        
        let embeds: [Embed]
    }
}


// MARK: - DiscordWebhookDTO.Request + QRCodeFailureReport

extension DiscordWebhookDTO.Request {
    private enum Color {
        static let red = 0xFF0000
        static let orange = 0xFFA500
    }

    /// Discord가 필드 값 하나에 허용하는 글자 수입니다. 넘으면 알림 전체가 거부됩니다.
    private static let maximumFieldLength = 1_024
    /// 메시지 전체 상한(6,000자)을 넘지 않도록 주소에 쓰는 필드 수를 제한합니다.
    private static let maximumURLFieldCount = 4

    init(report: QRCodeFailureReport, appDescription: String = Self.currentAppDescription) {
        let needsReview = QRCodeFailureReportPolicy(reason: report.reason).severity == .needsReview
        var fields = [
            Field(name: "🍎 Platform", value: "iOS", inline: true),
            Field(name: "📱 App", value: appDescription, inline: true),
            Field(name: "🏷️ Brand", value: report.brand?.description ?? "미등록", inline: true),
            Field(name: "🔎 Reason", value: report.reason.code, inline: true),
            Field(name: "🌐 Host", value: report.sourceURL.host() ?? "Unknown Host", inline: true)
        ]
        if let request = report.request {
            fields.append(Field(name: "📍 Failed Request", value: "\(request.stage) / \(request.host ?? "-")", inline: true))
        }
        if let userID = report.userID {
            fields.append(Field(name: "👤 User ID", value: "\(userID)", inline: true))
        }

        self.init(embeds: [
            Embed(
                title: report.reason.title,
                description: report.reason.summary,
                color: needsReview ? Color.orange : Color.red,
                fields: fields + Self.urlFields(for: report.sourceURL)
            )
        ])
    }

    private static func urlFields(for url: URL) -> [Field] {
        var remainder = url.absoluteString[...]
        var fields: [Field] = []
        while remainder.isEmpty == false, fields.count < maximumURLFieldCount {
            let name = fields.isEmpty ? "🔗 Full URL" : "🔗 Full URL (이어서)"
            fields.append(Field(name: name, value: String(remainder.prefix(maximumFieldLength)), inline: false))
            remainder = remainder.dropFirst(maximumFieldLength)
        }
        return fields
    }

    /// 개발 앱과 운영 앱이 같은 채널로 알릴 수 있어 버전, 배포 경로, 번들 ID를 함께 남깁니다.
    private static var currentAppDescription: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let bundleID = Bundle.main.bundleIdentifier ?? "-"
        return "\(version) / \(AppRuntimeEnvironment.distributionChannel.rawValue) / \(bundleID)"
    }
}


// MARK: - QRParsingFailure.Reason + Message

private extension QRParsingFailure.Reason {
    var title: String {
        switch self {
        case .unsupportedBrand: return "🚨 미지원 QR 코드 스캔 감지"
        case .unreachableHost: return "🚨 지원 브랜드 접속 불가"
        case .webViewDownloadFailed, .imageProcessingFailed: return "🚨 QR 사진 저장 실패"
        case .httpStatus, .contentUnavailable, .timedOut, .requestFailed: return "⚠️ QR 다운로드 확인 필요"
        default: return "🚨 QR 파싱 실패"
        }
    }

    var summary: String {
        switch self {
        case .unsupportedBrand: return "등록되지 않은 주소입니다. 새로운 브랜드이거나 기존 브랜드의 주소가 바뀌었을 수 있습니다."
        case .invalidURL: return "웹 주소가 아닌 QR입니다."
        case .unexpectedStructure: return "주소나 페이지 구조가 전략과 다릅니다. 브랜드 페이지가 바뀌었을 수 있습니다."
        case .invalidImage: return "내려받은 데이터가 이미지가 아닙니다. 이미지 주소가 바뀌었을 수 있습니다."
        case .contentUnavailable: return "서버가 사진이 없다고 응답했습니다. 만료일 수 있습니다."
        case .httpStatus: return "서버가 오류를 응답했습니다. 만료이거나 주소 규칙이 바뀌었을 수 있습니다."
        case .unreachableHost: return "실패한 요청의 호스트에 접속할 수 없습니다. 도메인이 바뀌었거나 종료되었을 수 있습니다."
        case .requestFailed: return "요청이 실패했습니다. 오류 코드를 확인해 주세요."
        case .timedOut: return "응답 시간이 초과되었습니다."
        case .offline: return "네트워크에 연결되어 있지 않습니다."
        case .networkRestricted: return "기기 설정이나 상태 때문에 통신할 수 없습니다."
        case .cancelled: return "요청이 취소되었습니다."
        case .webViewRequired: return "웹뷰로 받는 브랜드입니다."
        case .webViewDownloadFailed: return "웹뷰에서 사진을 내려받지 못했습니다."
        case .imageProcessingFailed: return "내려받은 사진을 처리하지 못했습니다."
        }
    }

    var code: String {
        switch self {
        case let .httpStatus(statusCode): return "httpStatus (\(statusCode))"
        case let .unreachableHost(code): return "unreachableHost (URLError \(code.rawValue))"
        case let .requestFailed(code): return "requestFailed (URLError \(code.rawValue))"
        case let .webViewDownloadFailed(domain, code): return "webViewDownloadFailed (\(domain) \(code))"
        default: return "\(self)"
        }
    }
}
