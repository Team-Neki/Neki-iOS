//
//  CollaborationClient.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Dependencies
import DependenciesMacros

@DependencyClient
struct CollaborationClient {
    /// 조건에 맞는 콜라보를 서버가 정한 순서로 한 페이지 받습니다. 맞는 콜라보가 없으면 빈 목록입니다.
    var fetchCollaborations: @Sendable (_ filter: CollaborationListFilter, _ page: Int, _ size: Int) async throws -> CollaborationPage
    /// 조건에 맞는 목록에서 고를 수 있는 브랜드·진행 상태 칩을 받습니다.
    var fetchFilterOptions: @Sendable (_ filter: CollaborationListFilter) async throws -> CollaborationFilterOptions
    /// 콜라보 탭 위쪽 배너에 넣을 진행 중 콜라보를 순서대로 받습니다.
    var fetchBanners: @Sendable () async throws -> [Collaboration]
    /// 콜라보 상세를 받습니다. 없거나 더는 볼 수 없는 콜라보면 `CollaborationError.notFound`를 던집니다.
    var fetchDetail: @Sendable (_ id: Collaboration.ID) async throws -> CollaborationDetail
}

extension CollaborationClient: DependencyKey {
    static let liveValue: CollaborationClient = {
        @Dependency(\.collaborationRepository) var repository
        return CollaborationClient(
            fetchCollaborations: { try await repository.fetchCollaborations(filter: $0, page: $1, size: $2) },
            fetchFilterOptions: { try await repository.fetchFilterOptions(filter: $0) },
            fetchBanners: { try await repository.fetchBanners() },
            fetchDetail: { try await repository.fetchDetail(id: $0) }
        )
    }()
}

extension DependencyValues {
    var collaborationClient: CollaborationClient {
        get { self[CollaborationClient.self] }
        set { self[CollaborationClient.self] = newValue }
    }
}
