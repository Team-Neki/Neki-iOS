//
//  DefaultArchiveMediaRepository+KakaoTalk.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import Foundation
import KakaoSDKCommon
import KakaoSDKShare
import KakaoSDKTemplate
import os
import UIKit

extension DefaultArchiveMediaRepository {
    @MainActor
    func canShareKakaoTalk() -> Bool {
        ShareApi.isKakaoTalkSharingAvailable()
    }

    @MainActor
    func shareKakaoTalk(link: PhotoShareLink, imageWidth: Int?, imageHeight: Int?) async throws {
        // 카카오 SDK를 초기화하지 않은 채 공유를 요청하면 앱이 종료됩니다. 앱 키를 먼저 확인해 오류로 돌립니다.
        _ = try KakaoSDK.shared.appKey()

        let message = FeedTemplate(shareLink: link, imageWidth: imageWidth, imageHeight: imageHeight)
        let kakaoTalkURL = try await makeKakaoTalkURL(message: message)
        // 메시지를 만드는 동안 사진 상세를 나갔으면 카카오톡을 열지 않습니다.
        try Task.checkCancellation()
        guard await UIApplication.shared.open(kakaoTalkURL) else { throw KakaoTalkShareError.cannotOpenKakaoTalk }
    }

    /// 카카오 서버에 메시지를 맡기고, 카카오톡의 공유 대상 선택 화면을 여는 주소를 받습니다.
    @MainActor
    private func makeKakaoTalkURL(message: FeedTemplate) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            ShareApi.shared.shareDefault(templatable: message) { result, error in
                guard let result else {
                    // 도메인 미등록 같은 설정 문제도 여기로 오므로, 화면에는 띄우지 않는 원인을 남깁니다.
                    Logger.data.error("카카오톡 공유 메시지를 만들지 못함: \(String(describing: error))")
                    continuation.resume(throwing: error ?? KakaoTalkShareError.missingResult)
                    return
                }
                continuation.resume(returning: result.url)
            }
        }
    }
}

extension FeedTemplate {
    /// 공유한 사진을 썸네일로 보여 주는 카카오톡 메시지입니다.
    ///
    /// 사진, 문구, 버튼 중 어디를 눌러도 공유 링크를 엽니다.
    /// 사진 크기를 모두 알 때만 함께 넘겨, 카카오톡이 썸네일을 사진 비율에 맞추게 합니다.
    init(shareLink: PhotoShareLink, imageWidth: Int?, imageHeight: Int?) {
        let link = Link(webUrl: shareLink.url, mobileWebUrl: shareLink.url)
        let hasImageSize = (imageWidth ?? 0) > 0 && (imageHeight ?? 0) > 0
        self.init(
            content: Content(
                title: "친구가 네컷 사진을 공유했어요",
                imageUrl: shareLink.thumbnailURL,
                imageWidth: hasImageSize ? imageWidth : nil,
                imageHeight: hasImageSize ? imageHeight : nil,
                description: "NEKI에서 7일 동안 볼 수 있어요",
                link: link
            ),
            buttons: [Button(title: "사진 보기", link: link)]
        )
    }
}

private enum KakaoTalkShareError: Error {
    /// 카카오 SDK가 결과와 오류를 모두 주지 않았습니다.
    case missingResult
    case cannotOpenKakaoTalk
}
