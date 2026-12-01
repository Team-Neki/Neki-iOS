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
}

extension ArchiveMediaClient: DependencyKey {
    static let liveValue: ArchiveMediaClient = {
        @Dependency(\.archiveMediaRepository) var repository
        return ArchiveMediaClient(
            fetchOriginalImageData: { try await repository.fetchOriginalImageData(from: $0) },
            canShareInstagramStory: { await repository.canShareInstagramStory() },
            shareInstagramStory: { try await repository.shareInstagramStory(imageData: $0) }
        )
    }()
}

extension DependencyValues {
    var archiveMediaClient: ArchiveMediaClient {
        get { self[ArchiveMediaClient.self] }
        set { self[ArchiveMediaClient.self] = newValue }
    }
}
