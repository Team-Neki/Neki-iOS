//
//  QRCodeHostRule.swift
//  Neki-iOS
//
//  Created by SwainYun on 12/29/26.
//

import Foundation

/// QR 주소의 호스트가 브랜드의 것인지 판별하는 규칙입니다. 대소문자는 구분하지 않습니다.
enum QRCodeHostRule: Equatable, Sendable {
    /// 도메인 자신과 그 하위 도메인
    case domain(String)
    /// `haru`, `haru1`, `haru12`처럼 접두어 뒤에 숫자만 붙는 하위 도메인
    case numberedSubdomain(prefix: String, domain: String)
}

extension QRCodeHostRule {
    func matches(_ host: String) -> Bool {
        let host = host.lowercased()
        switch self {
        case let .domain(domain):
            return host == domain || host.hasSuffix(".\(domain)")
        case let .numberedSubdomain(prefix, domain):
            let suffix = ".\(domain)"
            guard host.hasPrefix(prefix), host.hasSuffix(suffix), host.count >= prefix.count + suffix.count else { return false }
            return host.dropFirst(prefix.count).dropLast(suffix.count).allSatisfy { $0.isASCII && $0.isNumber }
        }
    }
}
