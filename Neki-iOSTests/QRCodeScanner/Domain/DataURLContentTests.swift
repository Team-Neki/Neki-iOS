//
//  DataURLContentTests.swift
//  Neki-iOSTests
//
//  Created by SwainYun on 1/2/27.
//

import Foundation
import Testing
@testable import Neki_iOS

struct DataURLContentTests {
    @Test("base64로 담긴 데이터와 형식을 읽는다", arguments: [
        "data:image/png;base64,AQID+/8=", "DATA:image/PNG;name=a.png;base64,AQID%2B/8%3D"
    ])
    func base64_isDecoded(string: String) throws {
        let content = try #require(DataURLContent(string))

        #expect(content.data == Data([0x01, 0x02, 0x03, 0xFB, 0xFF]))
        #expect(content.mimeType == "image/png")
    }

    @Test("퍼센트 인코딩된 글과 문자 집합을 읽는다")
    func percentEncodedText_isDecoded() throws {
        let content = try #require(DataURLContent("data:text/html;charset=utf-8,%3Cp%3E100%25%3C/p%3E"))

        #expect(content.data == Data("<p>100%</p>".utf8))
        #expect(content.mimeType == "text/html")
        #expect(content.textEncodingName == "utf-8")
    }

    @Test("퍼센트 인코딩된 이미지는 글자로 바꾸지 않고 바이트 그대로 읽는다")
    func percentEncodedBytes_areDecoded() throws {
        let content = try #require(DataURLContent("data:image/png,%89PNG%0D%0A%1a%0A"))

        #expect(content.data == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
    }

    @Test("형식이 없으면 글로 본다")
    func missingMIMEType_isPlainText() {
        #expect(DataURLContent("data:,a")?.mimeType == "text/plain")
    }

    @Test("해석할 수 없는 주소는 읽지 않는다", arguments: ["https://example.com/a,b", "data:", "data:image/png;base64,A"])
    func invalidURL_isRejected(string: String) {
        #expect(DataURLContent(string) == nil)
    }
}
