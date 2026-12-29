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
        ("example.com:8080/a", "https://example.com:8080/a"),
        ("example.com/a?next=https://other.com", "https://example.com/a?next=https://other.com")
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
        "안녕하세요",
        "https://",
        ""
    ])
    func url_rejectsOtherContent(string: String) {
        #expect(QRCodeWebURLParser.url(from: string) == nil)
    }
}
