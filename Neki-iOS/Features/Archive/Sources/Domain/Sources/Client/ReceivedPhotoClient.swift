//
//  ReceivedPhotoClient.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/4/26.
//

import Dependencies
import DependenciesMacros

@DependencyClient
struct ReceivedPhotoClient {
    /// 공유 링크의 토큰으로 사진을 받습니다. 더 볼 수 없는 링크면 `ReceivedPhotoError.linkUnavailable`을 던집니다.
    var fetchPhoto: @Sendable (_ token: String) async throws -> ReceivedPhoto
}

extension ReceivedPhotoClient: DependencyKey {
    static let liveValue: ReceivedPhotoClient = {
        @Dependency(\.receivedPhotoRepository) var repository
        return ReceivedPhotoClient(fetchPhoto: { try await repository.fetchPhoto(token: $0) })
    }()
}

extension DependencyValues {
    var receivedPhotoClient: ReceivedPhotoClient {
        get { self[ReceivedPhotoClient.self] }
        set { self[ReceivedPhotoClient.self] = newValue }
    }
}
