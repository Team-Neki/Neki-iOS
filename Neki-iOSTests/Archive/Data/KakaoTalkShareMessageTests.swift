//
//  KakaoTalkShareMessageTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/4/26.
//

import Foundation
import KakaoSDKTemplate
import Testing
@testable import Neki_iOS

struct KakaoTalkShareMessageTests {
    private let shareLink = PhotoShareLink(
        url: URL(string: "https://example.com/s/token")!,
        thumbnailURL: URL(string: "https://example.com/share/token")!
    )

    @Test("사진 썸네일과 문구, 사진 보기 버튼을 담고 어디를 눌러도 공유 링크를 연다")
    func message_opensShareLinkFromEveryPart() throws {
        let message = FeedTemplate(shareLink: shareLink, imageWidth: 1080, imageHeight: 1440)
        let button = try #require(message.buttons?.first)

        #expect(message.content.title == "친구가 네컷 사진을 공유했어요")
        #expect(message.content.description == "NEKI에서 7일 동안 볼 수 있어요")
        #expect(message.content.imageUrl == shareLink.thumbnailURL)
        #expect(message.buttons?.count == 1)
        #expect(button.title == "사진 보기")
        for link in [message.content.link, button.link] {
            #expect(link.webUrl == shareLink.url)
            #expect(link.mobileWebUrl == shareLink.url)
        }
    }

    @Test(
        "사진 크기는 가로와 세로를 모두 알 때만 넘긴다",
        arguments: [
            (1080, 1440, 1080, 1440),
            (nil, 1440, nil, nil),
            (1080, nil, nil, nil),
            (0, 1440, nil, nil)
        ] as [(Int?, Int?, Int?, Int?)]
    )
    func message_includesImageSizeOnlyWhenComplete(
        imageWidth: Int?,
        imageHeight: Int?,
        expectedWidth: Int?,
        expectedHeight: Int?
    ) {
        let message = FeedTemplate(shareLink: shareLink, imageWidth: imageWidth, imageHeight: imageHeight)

        #expect(message.content.imageWidth == expectedWidth)
        #expect(message.content.imageHeight == expectedHeight)
    }
}
