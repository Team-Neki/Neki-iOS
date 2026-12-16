//
//  AppRouteLinkParserTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/4/26.
//

import Foundation
import Testing
@testable import Neki_iOS

private let token = "q3Zb9Yx0vP2mK7tR1sW8nL4cF6hJ5dG0aE2uI9oB3xQ"

struct AppRouteLinkParserTests {
    @Test(
        "공유 웹이 앱을 여는 주소는 앱 링크든 앱 스킴이든 공유받은 사진으로 해석한다",
        arguments: [
            "https://neki.suitestudy.com/app/share/photo/\(token)",
            "https://neki.suitestudy.com/app/dev/share/photo/\(token)",
            "neki://neki.suitestudy.com/app/share/photo/\(token)",
            "neki-dev://neki.suitestudy.com/app/dev/share/photo/\(token)",
            "https://neki.suitestudy.com/app/share/photo/\(token)/?utm_source=kakaotalk"
        ]
    )
    func parse_receivedPhotoLink(link: String) throws {
        let url = try #require(URL(string: link))

        #expect(try AppRouteLinkParser().parse(url) == .receivedPhoto(token: token))
    }

    @Test(
        "공유받은 사진의 주소가 아니거나 토큰이 잘못됐으면 받지 않는다",
        arguments: [
            "https://neki.suitestudy.com",
            "https://neki.suitestudy.com/app/share/photo",
            "https://neki.suitestudy.com/app/share/photo/short-token",
            "https://neki.suitestudy.com/app/share/album/\(token)",
            "https://neki.suitestudy.com/app/stg/share/photo/\(token)",
            "https://example.com/app/share/photo/\(token)",
            "kakao1234://neki.suitestudy.com/app/share/photo/\(token)"
        ]
    )
    func parse_otherLink_throws(link: String) throws {
        let url = try #require(URL(string: link))

        #expect(throws: AppRouteLinkError.self) { try AppRouteLinkParser().parse(url) }
    }

    @Test(
        "앱 스킴으로 여는 기존 화면 주소는 그대로 해석하고, 같은 주소를 https로는 받지 않는다",
        arguments: [("map", AppRouteRequest.map), ("archive/photo/3", .archivePhoto(3)), ("notification", .notificationList)]
    )
    func parse_screenLink(path: String, expected: AppRouteRequest) throws {
        let parser = AppRouteLinkParser()
        let appURL = try #require(URL(string: "neki://\(path)"))
        let webURL = try #require(URL(string: "https://\(path)"))

        #expect(try parser.parse(appURL) == expected)
        #expect(throws: AppRouteLinkError.unsupportedScheme) { try parser.parse(webURL) }
    }
}
