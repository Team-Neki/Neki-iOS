//
//  QRCodeWebURLParserTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 12/29/26.
//

import Foundation
import Testing
@testable import Neki_iOS

struct QRCodeWebURLParserTests {
    @Test("웹 주소를 읽고 빠진 스킴과 공백을 보정한다", arguments: [
        ("https://example.com/a?b=c", "https://example.com/a?b=c"),
        ("HTTP://example.com/a", "HTTP://example.com/a"),
        (" https://example.com/a\n", "https://example.com/a"),
        ("www.example.com/a", "https://www.example.com/a"),
        ("www.example.com", "https://www.example.com"),
        ("example.com?id=1", "https://example.com?id=1"),
        ("photoqr3.kr/R/id/index.html", "http://photoqr3.kr/R/id/index.html"),
        ("haru4.mx2.co.kr/@id", "http://haru4.mx2.co.kr/@id"),
        ("https://photoqr3.kr/R/id", "https://photoqr3.kr/R/id"),
        ("https://example.com:8080/a", "https://example.com:8080/a"),
        ("example.com/a?next=https://other.com", "https://example.com/a?next=https://other.com"),
        ("new-brand.example.com/a", "https://new-brand.example.com/a"),
        ("사진.com/abc", "https://xn--vf4bi0o.com/abc"),
        ("https://example.com/login\nPW: secret", "https://example.com/login"),
        ("https://haru4.mx2.co.kr/@id 2026-12-30", "https://haru4.mx2.co.kr/@id"),
        ("https://example.com/a\tmemo", "https://example.com/a"),
        ("https://example.com?id=1\r\nmemo", "https://example.com?id=1")
    ])
    func url_readsWebAddress(string: String, expected: String) {
        #expect(QRCodeWebURLParser.url(from: string)?.absoluteString == expected)
    }

    @Test("웹 주소가 아닌 내용은 주소로 읽지 않는다", arguments: [
        "WIFI:S:home;T:WPA;P:password;;",
        "otpauth://totp/Example:user?secret=ABC",
        "com.example.app://token",
        "mailto:user@example.com",
        "user@example.com",
        "tel:01012345678",
        "geo:37.5,127.0",
        "my.secret.password",
        "report.pdf",
        "eyJhbGci.eyJzdWIi.SflKxwRJ",
        "com.example.app:/oauth?code=SECRET",
        "com.example.app:123456",
        "com.example.app:8080/oauth?code=SECRET",
        "com.example.app:8080?code=SECRET",
        "S3cret!.abc/x",
        "key=abc.def/xyz",
        "-ab.cd/x",
        "user%40example.com/a",
        "hunter.two?",
        "example.com/a password",
        "https:// password",
        "https://P4ssw0rd my note",
        "https://my.secret password/x",
        "https://example .com/photo/1",
        "ab-.com/x",
        "안녕하세요",
        "https://",
        ""
    ])
    func url_rejectsOtherContent(string: String) {
        #expect(QRCodeWebURLParser.url(from: string) == nil)
    }

    @Test("다른 앱의 링크는 앞뒤 공백이 있어도 미지원 브랜드로 안내한다")
    func guidance_ignoresSurroundingWhitespace() {
        guard case .unsupportedBrand = QRCodeWebURLParser.guidanceForNonWebContent(" otpauth://totp/Example\n") else {
            Issue.record("미지원 안내가 필요합니다.")
            return
        }
    }
}
