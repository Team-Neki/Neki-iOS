//
//  ArchiveMediaClient.swift
//  Neki-iOS
//
//  Created by SwainYun on 7/3/26.
//

import Dependencies
import DependenciesMacros
import Foundation

@DependencyClient
struct ArchiveMediaClient {
    var fetchOriginalImageData: @Sendable (_ url: URL) async throws -> Data
    /// 인스타그램 스토리로 사진을 넘길 수 있는지(인스타그램이 설치되어 있는지)입니다.
    var canShareInstagramStory: @Sendable () async -> Bool = { false }
    /// 사진을 인스타그램 스토리로 넘깁니다. 인스타그램을 열지 못하면 오류를 던집니다.
    var shareInstagramStory: @Sendable (_ imageData: Data) async throws -> Void
    /// 카카오톡으로 공유 링크를 보낼 수 있는지(카카오톡이 설치되어 있는지)입니다.
    var canShareKakaoTalk: @Sendable () async -> Bool = { false }
    /// 공유 링크를 담은 메시지로 카카오톡의 공유 대상 선택 화면을 엽니다. 카카오톡을 열지 못하면 오류를 던집니다.
    var shareKakaoTalk: @Sendable (_ link: PhotoShareLink, _ imageWidth: Int?, _ imageHeight: Int?) async throws -> Void
}

extension ArchiveMediaClient: DependencyKey {
    static let liveValue: ArchiveMediaClient = {
        @Dependency(\.archiveMediaRepository) var repository
        return ArchiveMediaClient(
            fetchOriginalImageData: { try await repository.fetchOriginalImageData(from: $0) },
            canShareInstagramStory: { await repository.canShareInstagramStory() },
            shareInstagramStory: { try await repository.shareInstagramStory(imageData: $0) },
            canShareKakaoTalk: { await repository.canShareKakaoTalk() },
            shareKakaoTalk: { try await repository.shareKakaoTalk(link: $0, imageWidth: $1, imageHeight: $2) }
        )
    }()
}

extension DependencyValues {
    var archiveMediaClient: ArchiveMediaClient {
        get { self[ArchiveMediaClient.self] }
        set { self[ArchiveMediaClient.self] = newValue }
    }
}
