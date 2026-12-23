//
//  DefaultArchiveMediaRepositoryTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/24/26.
//

import Foundation
import Testing
import UIKit
@testable import Neki_iOS

@MainActor
struct DefaultArchiveMediaRepositoryTests {
    /// 진짜 클립보드 대신 테스트마다 따로 만들어 쓰고, 내용은 읽지 않습니다.
    /// 진짜 클립보드의 내용을 읽으면 iOS가 붙여넣기 허용 창을 띄워 테스트가 멈출 수 있습니다.
    private let pasteboard = UIPasteboard.withUniqueName()
    private let imageData = Data([0x01, 0x02, 0x03])

    @Test("스토리를 여는 주소에 Facebook 앱 ID를 넣고, 사진은 클립보드에 담아 넘긴다")
    func shareInstagramStory_opensURLWithFacebookAppID() async throws {
        var openedURL: URL?
        let repository = DefaultArchiveMediaRepository(
            facebookAppID: "1234",
            pasteboard: pasteboard,
            canOpenURL: { _ in true },
            openURL: { url in
                openedURL = url
                return true
            }
        )

        try await repository.shareInstagramStory(imageData: imageData)

        #expect(openedURL?.absoluteString == "instagram-stories://share?source_application=1234")
        #expect(pasteboard.contains(pasteboardTypes: ["com.instagram.sharedSticker.backgroundImage"]))
    }

    @Test("앱 설정에 Facebook 앱 ID가 들어 있다")
    func shareInstagramStory_usesFacebookAppIDInInfoPlist() async throws {
        var openedURL: URL?
        let repository = DefaultArchiveMediaRepository(
            pasteboard: pasteboard,
            canOpenURL: { _ in true },
            openURL: { url in
                openedURL = url
                return true
            }
        )

        try await repository.shareInstagramStory(imageData: imageData)

        let url = try #require(openedURL)
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        let appID = try #require(queryItems?.first { $0.name == "source_application" }?.value)
        #expect(Int(appID) != nil)
    }
}
