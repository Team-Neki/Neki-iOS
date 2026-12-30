//
//  QRCodeWebURLParser.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation

/// QR에 담긴 글자에서 웹 주소를 읽습니다.
///
/// - Important: QR에는 Wi-Fi 비밀번호나 2단계 인증 키도 담길 수 있습니다. 웹 주소로 읽히지 않은 내용은 앱 밖으로 보내지 않습니다.
enum QRCodeWebURLParser {
    private static let webSchemes: Set<String> = ["http", "https"]
    /// `http` 접속을 허용한 도메인입니다. Info.plist의 `NSExceptionDomains`와 맞춥니다.
    private static let insecureHosts: [QRCodeHostRule] = [
        .domain("mx2.co.kr"),
        .domain("photoqr3.kr"),
        .domain("thesaycheese.co.kr")
    ]

    /// 앞뒤 공백을 지우고, 스킴이 빠진 주소에는 붙여서 읽습니다.
    ///
    /// 주소 뒤에 공백이나 줄바꿈으로 이어진 글자는 주소가 아니므로 버립니다.
    /// 이때 경로나 쿼리가 없으면 호스트 중간에서 잘렸을 수 있어 주소로 보지 않습니다.
    /// 스킴이 없으면 비밀번호나 파일 이름도 도메인처럼 보일 수 있어, 경로나 쿼리가 있거나 `www.`로 시작할 때만 주소로 봅니다.
    /// `com.example.app:8080/path`는 포트가 있는 주소인지 다른 앱의 링크인지 알 수 없어, 스킴 없이 콜론이 있으면 주소로 보지 않습니다.
    static func url(from qrCodeString: String) -> URL? {
        let trimmed = qrCodeString.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = String(trimmed.prefix { $0.isWhitespace == false })
        guard let url = URL(string: address),
              let scheme = url.scheme?.lowercased(),
              address.lowercased().hasPrefix("\(scheme)://")
        else { return urlByAddingScheme(to: trimmed) }

        guard webSchemes.contains(scheme), url.host()?.isEmpty == false else { return nil }
        guard address == trimmed || hasPathOrQuery(url) else { return nil }
        return url
    }

    /// 웹 주소가 아닌 QR의 화면 안내입니다. 다른 앱의 링크는 미지원 브랜드로 안내합니다.
    static func guidanceForNonWebContent(_ qrCodeString: String) -> QRParseError {
        let trimmed = qrCodeString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard URL(string: trimmed)?.host() == nil else { return .unsupportedBrand }
        return .invalidURL
    }
}

private extension QRCodeWebURLParser {
    static func urlByAddingScheme(to string: String) -> URL? {
        guard string.contains(where: \.isWhitespace) == false,
              let url = URL(string: "https://\(string)"),
              // 메일 주소는 사용자 정보가 있는 주소로 읽힙니다.
              url.user() == nil,
              let host = url.host(),
              isDomainName(host),
              hasColonBeforePath(string) == false,
              host.lowercased().hasPrefix("www.") || hasPathOrQuery(url)
        else { return nil }

        guard insecureHosts.contains(where: { $0.matches(host) }) else { return url }
        return URL(string: "http://\(string)")
    }

    static func hasPathOrQuery(_ url: URL) -> Bool {
        url.path().isEmpty == false || url.query()?.isEmpty == false
    }

    static func hasColonBeforePath(_ string: String) -> Bool {
        string.prefix { "/?#".contains($0) == false }.contains(":")
    }

    static func isDomainName(_ host: String) -> Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy(isDomainLabel), let topLevelDomain = labels.last else { return false }
        return topLevelDomain.count >= 2 && topLevelDomain.allSatisfy(\.isLetter)
    }

    static func isDomainLabel(_ label: Substring) -> Bool {
        // 한글 도메인은 퍼센트 인코딩된 상태로 들어옵니다.
        guard let name = label.removingPercentEncoding,
              name.isEmpty == false, name.hasPrefix("-") == false, name.hasSuffix("-") == false
        else { return false }
        return name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
    }
}
